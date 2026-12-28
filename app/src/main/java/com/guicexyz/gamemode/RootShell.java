package com.guicexyz.gamemode;
import android.content.Context;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
public class RootShell {
    public static String runSu(String command) {
        StringBuilder out = new StringBuilder();
        try {
            Process p = Runtime.getRuntime().exec("su");
            OutputStream os = p.getOutputStream();
            os.write((command + "\nexit\n").getBytes("UTF-8"));
            os.flush();
            os.close();
            BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream(), "UTF-8"));
            BufferedReader e = new BufferedReader(new InputStreamReader(p.getErrorStream(), "UTF-8"));
            String line;
            while ((line = r.readLine()) != null) out.append(line).append("\n");
            while ((line = e.readLine()) != null) out.append(line).append("\n");
            p.waitFor();
        } catch (Exception ex) {
            out.append("ERR: ").append(ex.getMessage()).append("\n");
        }
        return out.toString();
    }
    public static boolean hasRoot() {
        String r = runSu("id -u");
        return r != null && r.trim().equals("0");
    }
    public static File ensureScript(Context ctx) {
        File f = new File(ctx.getFilesDir(), "game-mode.sh");
        try {
            if (!f.exists()) {
                InputStream in = ctx.getAssets().open("game-mode.sh");
                OutputStream out = new FileOutputStream(f);
                byte[] buf = new byte[8192];
                int n;
                while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                in.close();
                out.close();
            }
            f.setExecutable(true, false);
        } catch (Exception ignored) {
        }
        return f;
    }
    public static String runGameMode(Context ctx, String args) {
        File script = ensureScript(ctx);
        return runSu("sh " + script.getAbsolutePath() + " " + args);
    }
    public static String readTemp() {
        File dir = new File("/sys/class/thermal");
        File[] zones = dir.listFiles();
        if (zones != null) {
            for (File z : zones) {
                File temp = new File(z, "temp");
                try {
                    FileInputStream in = new FileInputStream(temp);
                    byte[] buf = new byte[32];
                    int n = in.read(buf);
                    in.close();
                    if (n <= 0) continue;
                    String s = new String(buf, 0, n, "UTF-8").trim();
                    long v = Long.parseLong(s);
                    if (v > 1000) return String.format("%.1f", v / 1000.0);
                    if (v > 100) return String.format("%.1f", v / 10.0);
                    return String.valueOf(v);
                } catch (Exception ignored) {
                }
            }
        }
        return "?";
    }
    public static String readGovernor() {
        try {
            File f = new File("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor");
            FileInputStream in = new FileInputStream(f);
            byte[] buf = new byte[64];
            int n = in.read(buf);
            in.close();
            if (n > 0) return new String(buf, 0, n, "UTF-8").trim();
        } catch (Exception ignored) {
        }
        return "?";
    }
}
