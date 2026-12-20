// Ghidra headless script: DecompileFuncs.java <out.c> <addr> [<addr> ...]  (addresses 0x...); writes each function's C. Or: DecompileFuncs.java <out.c> all (every function).
import ghidra.app.script.GhidraScript;
import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.program.model.address.Address;
import ghidra.program.model.listing.Function;
import java.io.PrintWriter;

public class DecompileFuncs extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        DecompInterface di = new DecompInterface();
        di.openProgram(currentProgram);
        try (PrintWriter w = new PrintWriter(a[0])) {
            if (a.length == 2 && a[1].equals("all")) {   // every function, 20 s each
                for (Function f : currentProgram.getFunctionManager().getFunctions(true)) {
                    if (f.getBody().getNumAddresses() > 6000) continue;
                    DecompileResults r = di.decompileFunction(f, 20, monitor);
                    w.println("// ==== " + f.getName() + " @ " + f.getEntryPoint() + " size " + f.getBody().getNumAddresses());
                    if (r.decompileCompleted()) w.println(r.getDecompiledFunction().getC());
                }
                return;
            }
            for (int i = 1; i < a.length; i++) {
                Address ad = toAddr(Long.decode(a[i]));
                Function f = getFunctionContaining(ad);
                if (f == null) { w.println("// ==== no function at " + a[i]); continue; }
                DecompileResults r = di.decompileFunction(f, 90, monitor);
                w.println("// ==== " + f.getName() + " @ " + f.getEntryPoint() + " size " + f.getBody().getNumAddresses());
                w.println(r.decompileCompleted() ? r.getDecompiledFunction().getC() : "// failed: " + r.getErrorMessage());
            }
        }
    }
}
