package dev.csn.exporter;

import com.google.gson.*;
import com.mojang.serialization.JsonOps;
import mezz.jei.api.IModPlugin;
import mezz.jei.api.JeiPlugin;
import mezz.jei.api.gui.ingredient.IRecipeSlotView;
import mezz.jei.api.ingredients.ITypedIngredient;
import mezz.jei.api.recipe.category.IRecipeCategory;
import mezz.jei.api.runtime.IJeiRuntime;
import net.minecraft.client.Minecraft;
import net.minecraft.core.RegistryAccess;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.resources.RegistryOps;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.world.item.ItemStack;
import net.minecraft.world.item.crafting.Recipe;
import net.minecraft.world.item.crafting.RecipeHolder;
import net.neoforged.neoforge.fluids.FluidStack;
import java.util.*;

@JeiPlugin
public final class JeiExportPlugin implements IModPlugin {
    @Override public ResourceLocation getPluginUid() {
        return ResourceLocation.fromNamespaceAndPath(RecipeExporter.ID,"export");
    }
    @Override public void onRuntimeAvailable(IJeiRuntime runtime) {
        RecipeExporter.jeiSource = () -> new CategoryIterator(runtime, Minecraft.getInstance().level.registryAccess());
    }
    @Override public void onRuntimeUnavailable() { RecipeExporter.jeiSource = null; }

    private static final class CategoryIterator implements Iterator<JsonObject> {
        final IJeiRuntime runtime;
        final RegistryAccess access;
        final Iterator<IRecipeCategory<?>> categories;
        Iterator<JsonObject> current = Collections.emptyIterator();
        CategoryIterator(IJeiRuntime runtime, RegistryAccess access) {
            this.runtime = runtime; this.access = access;
            categories = runtime.getRecipeManager().createRecipeCategoryLookup().get().iterator();
        }
        @Override public boolean hasNext() {
            while (!current.hasNext() && categories.hasNext()) {
                IRecipeCategory<?> category = categories.next();
                try { current = categoryRows(category,runtime,access); }
                catch (Exception | LinkageError e) {
                    current = List.of(RecipeExporter.error("jei",category.getRecipeType().getUid().toString(),e)).iterator();
                }
            }
            return current.hasNext();
        }
        @Override public JsonObject next() {
            if (!hasNext()) throw new NoSuchElementException();
            return current.next();
        }
    }

    private static <T> Iterator<JsonObject> categoryRows(IRecipeCategory<T> category, IJeiRuntime runtime, RegistryAccess access) {
        Iterator<T> recipes = runtime.getRecipeManager().createRecipeLookup(category.getRecipeType()).get().iterator();
        String categoryId = category.getRecipeType().getUid().toString();
        return new Iterator<>() {
            int position;
            @Override public boolean hasNext() { return recipes.hasNext(); }
            @Override public JsonObject next() {
                int index = position++;
                try { return row(category,recipes.next(),runtime,access,index); }
                catch (Exception | LinkageError e) { return RecipeExporter.error("jei",categoryId+"#"+index,e); }
            }
        };
    }

    private static <T> JsonObject row(IRecipeCategory<T> category, T recipe, IJeiRuntime runtime,
                                      RegistryAccess access, int index) {
        JsonObject obj = new JsonObject();
        obj.addProperty("source","jei_visible");
        obj.addProperty("category",category.getRecipeType().getUid().toString());
        obj.addProperty("category_title",category.getTitle().getString());
        obj.addProperty("category_index",index);
        ResourceLocation id = category.getRegistryName(recipe);
        if (id == null && recipe instanceof RecipeHolder<?> holder) id = holder.id();
        if (id != null) obj.addProperty("id",id.toString());
        else obj.addProperty("display_key",category.getRecipeType().getUid()+"#"+index);
        obj.addProperty("automation_ready",false);
        obj.addProperty("display_only",true);
        Recipe<?> underlying = recipe instanceof RecipeHolder<?> holder ? holder.value()
            : recipe instanceof Recipe<?> r ? r : null;
        if (underlying != null) {
            try { RecipeExporter.rawRecipe(obj,underlying,access); }
            catch (Exception | LinkageError e) { obj.addProperty("raw_warning",e.toString()); }
        }
        // JEI represents what the user can see; slots need not equal exact recipe semantics.
        obj.addProperty("automation_ready",false);
        obj.addProperty("planner_candidate",false);
        var layout = runtime.getRecipeManager().createRecipeLayoutDrawable(category,recipe,
            runtime.getJeiHelpers().getFocusFactory().getEmptyFocusGroup());
        if (layout.isEmpty()) {
            obj.addProperty("error","JEI could not construct the recipe layout");
            return obj;
        }
        JsonArray slots = new JsonArray();
        int i=0;
        for (IRecipeSlotView view : layout.get().getRecipeSlotsView().getSlotViews()) {
            JsonArray alts = new JsonArray();
            Set<String> seen = new HashSet<>();
            for (ITypedIngredient<?> typed : view.getAllIngredients().toList()) {
                JsonObject ingredient = ingredient(typed,runtime,access);
                if (seen.add(ingredient.toString())) alts.add(ingredient);
            }
            JsonObject slot = RecipeExporter.slot(view.getRole().name().toLowerCase(Locale.ROOT),i++,alts);
            view.getSlotName().ifPresent(name -> slot.addProperty("name",name));
            slots.add(slot);
        }
        obj.add("slots",slots);
        return obj;
    }
    private static <T> JsonObject ingredient(ITypedIngredient<T> typed, IJeiRuntime runtime, RegistryAccess access) {
        T value = typed.getIngredient();
        if (value instanceof ItemStack stack) return RecipeExporter.item(stack,access);
        if (value instanceof FluidStack fluid) {
            JsonObject obj = new JsonObject();
            obj.addProperty("kind","fluid");
            obj.addProperty("id",BuiltInRegistries.FLUID.getKey(fluid.getFluid()).toString());
            obj.addProperty("amount",fluid.getAmount());
            obj.addProperty("unit","mB");
            FluidStack.CODEC.encodeStart(RegistryOps.create(JsonOps.INSTANCE,access),fluid)
                .result().ifPresent(json -> obj.add("stack",json));
            return obj;
        }
        JsonObject obj = new JsonObject();
        obj.addProperty("kind","other");
        obj.addProperty("ingredient_type",typed.getType().getUid());
        var helper = runtime.getIngredientManager().getIngredientHelper(typed.getType());
        obj.addProperty("id",helper.getResourceLocation(value).toString());
        obj.addProperty("amount",helper.getAmount(value));
        obj.addProperty("display_name",helper.getDisplayName(value));
        return obj;
    }
}
