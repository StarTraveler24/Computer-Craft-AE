package dev.csn.exporter;

import com.google.gson.*;
import com.google.gson.stream.JsonWriter;
import com.mojang.serialization.JsonOps;
import net.minecraft.client.Minecraft;
import net.minecraft.client.multiplayer.ClientPacketListener;
import net.minecraft.commands.Commands;
import net.minecraft.core.RegistryAccess;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.network.chat.Component;
import net.minecraft.world.item.ItemStack;
import net.minecraft.world.item.crafting.*;
import net.minecraft.resources.RegistryOps;
import net.neoforged.api.distmarker.Dist;
import net.neoforged.fml.common.Mod;
import net.neoforged.neoforge.common.NeoForge;
import net.neoforged.neoforge.client.event.RegisterClientCommandsEvent;
import net.neoforged.neoforge.client.event.ClientTickEvent;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.function.Supplier;

@Mod(value = RecipeExporter.ID, dist = Dist.CLIENT)
public final class RecipeExporter {
    public static final String ID = "csn_recipe_exporter";
    private static final Gson GSON = new GsonBuilder().disableHtmlEscaping().create();
    // Installed by the optional JEI plugin; core never loads JEI classes directly.
    static volatile Supplier<Iterator<JsonObject>> jeiSource;
    private Job job;

    public RecipeExporter() {
        NeoForge.EVENT_BUS.addListener(this::registerCommands);
        NeoForge.EVENT_BUS.addListener(this::tick);
    }
    private void registerCommands(RegisterClientCommandsEvent event) {
        event.getDispatcher().register(Commands.literal("csnexport")
            .executes(ctx -> start(true))
            .then(Commands.literal("synced").executes(ctx -> start(false)))
            .then(Commands.literal("cancel").executes(ctx -> {
                if (job != null) { job.abort(); job = null; say("Export cancelled."); }
                else say("No export is running.");
                return 1;
            }))
            .then(Commands.literal("status").executes(ctx -> {
                say(job == null ? "No export is running." : job.status());
                return 1;
            })));
    }
    private static void say(String message) {
        Minecraft mc = Minecraft.getInstance();
        if (mc.player != null) mc.player.displayClientMessage(Component.literal("[CSN] " + message), false);
    }
    private int start(boolean includeJei) {
        Minecraft mc = Minecraft.getInstance();
        if (job != null) { say("Export already running."); return 0; }
        if (mc.level == null || mc.getConnection() == null) {
            say("Join a world or server first."); return 0;
        }
        try {
            job = new Job(mc, includeJei);
            say("Export started. Keep this world open. /csnexport status or cancel.");
            return 1;
        } catch (Exception e) { say("Could not start: " + e); return 0; }
    }
    private void tick(ClientTickEvent.Post event) {
        if (job == null) return;
        Minecraft mc = Minecraft.getInstance();
        if (mc.getConnection() != job.connection || mc.level != job.level) {
            job.abort(); job = null; say("Export cancelled: disconnected."); return;
        }
        try {
            if (job.advance()) { say("Saved " + job.target + " (" + job.status() + ")"); job = null; }
        } catch (Exception | LinkageError e) {
            job.abort(); job = null; say("Export failed: " + e);
        }
    }
    static JsonObject item(ItemStack stack, RegistryAccess access) {
        JsonObject obj = new JsonObject();
        obj.addProperty("kind","item");
        obj.addProperty("id", BuiltInRegistries.ITEM.getKey(stack.getItem()).toString());
        obj.addProperty("amount", stack.getCount());
        obj.addProperty("max_stack", stack.getMaxStackSize());
        obj.addProperty("has_components", !stack.getComponentsPatch().isEmpty());
        ItemStack.CODEC.encodeStart(RegistryOps.create(JsonOps.INSTANCE, access), stack)
            .result().ifPresent(json -> obj.add("stack",json));
        return obj;
    }
    static JsonObject slot(String role, int index, JsonArray alternatives) {
        JsonObject s = new JsonObject();
        s.addProperty("role", role); s.addProperty("index",index);
        s.add("alternatives", alternatives); return s;
    }
    static JsonObject error(String source, String id, Throwable exception) {
        JsonObject obj = new JsonObject(); obj.addProperty("source", source);
        obj.addProperty("id",id); obj.addProperty("error",exception.toString());
        obj.addProperty("automation_ready",false); return obj;
    }
    static void rawRecipe(JsonObject obj, Recipe<?> recipe, RegistryAccess access) {
        obj.addProperty("serializer", BuiltInRegistries.RECIPE_SERIALIZER.getKey(recipe.getSerializer()).toString());
        obj.addProperty("type", BuiltInRegistries.RECIPE_TYPE.getKey(recipe.getType()).toString());
        obj.addProperty("special", recipe.isSpecial());
        var encoded = Recipe.CODEC.encodeStart(RegistryOps.create(JsonOps.INSTANCE, access), recipe);
        encoded.result().ifPresent(json -> obj.add("recipe_json", json));
        encoded.error().ifPresent(e -> obj.addProperty("codec_error", e.message()));
        JsonArray slots = new JsonArray();
        int i = 0;
        for (Ingredient ing : recipe.getIngredients()) {
            JsonArray alts = new JsonArray();
            for (ItemStack stack : ing.getItems()) if (!stack.isEmpty()) alts.add(item(stack,access));
            slots.add(slot("input", i++, alts));
        }
        ItemStack result = recipe.getResultItem(access);
        if (!result.isEmpty()) {
            JsonArray alts = new JsonArray(); alts.add(item(result,access));
            slots.add(slot("output",0,alts));
        }
        obj.add("item_slots", slots);
        if (recipe instanceof ShapedRecipe shaped) {
            obj.addProperty("width", shaped.getWidth());
            obj.addProperty("height", shaped.getHeight());
        }
        // Only these exact vanilla serializers are candidates for generic turtle crafting.
        String serializer = obj.get("serializer").getAsString();
        boolean simple = serializer.equals("minecraft:crafting_shaped") || serializer.equals("minecraft:crafting_shapeless");
        obj.addProperty("automation_ready", false);
        obj.addProperty("planner_candidate", simple && !recipe.isSpecial() && obj.has("recipe_json") && !result.isEmpty());
    }
    private static JsonObject synced(RecipeHolder<?> holder, RegistryAccess access) {
        JsonObject obj = new JsonObject();
        obj.addProperty("source","server_synced");
        obj.addProperty("id",holder.id().toString());
        try { rawRecipe(obj,holder.value(),access); }
        catch (Exception | LinkageError e) { obj.addProperty("error",e.toString()); obj.addProperty("automation_ready",false); obj.addProperty("planner_candidate",false); }
        return obj;
    }
    private static final class Job {
        final ClientPacketListener connection;
        final net.minecraft.client.multiplayer.ClientLevel level;
        final RegistryAccess access;
        final Iterator<RecipeHolder<?>> recipes;
        final Path target, partial;
        final JsonWriter writer;
        final Supplier<Iterator<JsonObject>> jei;
        Iterator<JsonObject> jeiIterator = Collections.emptyIterator();
        int synced, syncedErrors, jeiCount, jeiErrors;
        boolean syncedDone, closed;
        Job(Minecraft mc, boolean includeJei) throws IOException {
            connection = mc.getConnection();
            level = mc.level;
            access = level.registryAccess();
            ArrayList<RecipeHolder<?>> copy = new ArrayList<>(connection.getRecipeManager().getRecipes());
            copy.sort(Comparator.comparing(r -> r.id().toString()));
            recipes = copy.iterator();
            jei = includeJei ? jeiSource : null;
            Path path = mc.gameDirectory.toPath().resolve("csn-exports");
            Files.createDirectories(path);
            target = path.resolve("recipes-" + UUID.randomUUID() + ".json");
            partial = Files.createTempFile(path,"recipes-", ".partial");
            writer = new JsonWriter(Files.newBufferedWriter(partial,StandardCharsets.UTF_8));
            try {
                writer.beginObject();
                writer.name("schema_version").value(1);
                writer.name("minecraft").value("1.21.1");
                writer.name("exporter").value("0.1.0");
                writer.name("exported_at").value(DateTimeFormatter.ISO_INSTANT.format(Instant.now()));
                writer.name("source").value(mc.isLocalServer() ? "singleplayer_client" : "multiplayer_client");
                writer.name("server_recipe_count").value(copy.size());
                writer.name("jei_requested").value(includeJei);
                writer.name("jei_available_at_start").value(jei != null);
                writer.name("server_synced").beginArray();
            } catch (IOException | RuntimeException e) { abort(); throw e; }
        }
        String status() { return synced + " synced (" + syncedErrors + " warnings), " + jeiCount + " JEI (" + jeiErrors + " warnings)"; }
        boolean advance() throws IOException {
            long deadline = System.nanoTime() + 8_000_000L;
            for (int i=0; i<32 && System.nanoTime()<deadline; i++) {
                if (!syncedDone) {
                    if (recipes.hasNext()) {
                        JsonObject r = synced(recipes.next(),access);
                        synced++; if (r.has("error") || r.has("codec_error")) syncedErrors++;
                        GSON.toJson(r,writer); continue;
                    }
                    writer.endArray(); writer.name("jei").beginArray(); syncedDone = true;
                    if (jei != null) {
                        try { jeiIterator = jei.get(); }
                        catch (Exception | LinkageError e) {
                            GSON.toJson(error("jei","runtime",e),writer); jeiErrors++;
                        }
                    }
                }
                if (jeiIterator.hasNext()) {
                    JsonObject r = jeiIterator.next(); jeiCount++;
                    if (r.has("error") || r.has("codec_error") || r.has("raw_warning")) jeiErrors++;
                    GSON.toJson(r,writer); continue;
                }
                writer.endArray();
                writer.name("counts").beginObject();
                writer.name("synced").value(synced);
                writer.name("synced_warnings").value(syncedErrors);
                writer.name("jei").value(jeiCount);
                writer.name("jei_warnings").value(jeiErrors);
                writer.endObject(); writer.name("complete").value(true); writer.endObject();
                writer.close(); closed = true;
                try { Files.move(partial,target,StandardCopyOption.ATOMIC_MOVE); }
                catch (AtomicMoveNotSupportedException e) { Files.move(partial,target); }
                return true;
            }
            return false;
        }
        void abort() {
            try { if (!closed) writer.close(); } catch (IOException ignored) {}
            try { Files.deleteIfExists(partial); } catch (IOException ignored) {}
        }
    }
}
