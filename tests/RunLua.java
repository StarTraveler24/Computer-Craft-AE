import org.squiddev.cobalt.*;
import org.squiddev.cobalt.compiler.LoadState;
import org.squiddev.cobalt.function.*;
import org.squiddev.cobalt.lib.Bit32Lib;
import org.squiddev.cobalt.lib.CoreLibraries;
import java.io.*;
import java.nio.file.*;

/** Runs a Lua file on Cobalt, CC:Tweaked's own Lua engine. See docs/RECIPE-PACKS.md. */
public class RunLua {
    public static void main(String[] a) throws Exception {
        LuaState state = new LuaState();
        CoreLibraries.standardGlobals(state);
        CoreLibraries.debugGlobals(state);
        Bit32Lib.add(state);
        state.globals().rawset("hostRead", LibFunction.create((LuaState s, LuaValue p) -> {
            try { return ValueFactory.valueOf(Files.readAllBytes(Path.of(p.toString()))); }
            catch (IOException e) { return Constants.NIL; }
        }));
        state.globals().rawset("hostPrint", LibFunction.create((LuaState s, LuaValue p) -> {
            System.out.println(p.toString()); return Constants.NIL;
        }));
        state.globals().rawset("ROM", ValueFactory.valueOf(a[1]));
        if (a.length > 2) state.globals().rawset("MODE", ValueFactory.valueOf(a[2]));
        try (InputStream in = new FileInputStream(a[0])) {
            LuaThread.runMain(state, LoadState.load(state, in, "@" + a[0], state.globals()));
        } catch (LuaError e) { System.err.println("FAILED: " + e.getMessage()); System.exit(1); }
    }
}
