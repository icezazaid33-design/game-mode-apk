package com.guicexyz.gamemode;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.widget.Button;
import android.widget.TextView;
import android.widget.Toast;
import androidx.appcompat.app.AppCompatActivity;
public class MainActivity extends AppCompatActivity {
    private TextView tvStatus;
    private TextView tvLog;
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);
        tvStatus = findViewById(R.id.tvStatus);
        tvLog = findViewById(R.id.tvLog);
        Button btnOn = findViewById(R.id.btnOn);
        Button btnOff = findViewById(R.id.btnOff);
        Button btnBoost = findViewById(R.id.btnBoost);
        Button btnStatus = findViewById(R.id.btnStatus);
        Button btnFloatOn = findViewById(R.id.btnFloatOn);
        Button btnFloatOff = findViewById(R.id.btnFloatOff);
        btnOn.setOnClickListener(v -> runGameMode("on", "กำลังเปิดโหมดเกม..."));
        btnOff.setOnClickListener(v -> runGameMode("off", "กำลังปิดโหมดเกม..."));
        btnBoost.setOnClickListener(v -> runGameMode("boost", "กำลังบูสต์..."));
        btnStatus.setOnClickListener(v -> runGameMode("status", "กำลังดูสถานะ..."));
        btnFloatOn.setOnClickListener(v -> startFloating());
        btnFloatOff.setOnClickListener(v -> stopFloating());
        refreshStatus();
        new Thread(() -> {
            final boolean root = RootShell.hasRoot();
            runOnUiThread(() -> {
                if (!root) {
                    Toast.makeText(this, "ไม่เจอ root — เครื่องต้องรูทก่อน", Toast.LENGTH_LONG).show();
                    appendLog("Root: ไม่เจอ (ต้องรูทก่อนถึงจะปรับ CPU/GPU ได้)\n");
                } else {
                    appendLog("Root: OK\n");
                }
            });
        }).start();
    }
    private void runGameMode(final String args, final String msg) {
        appendLog(msg + "\n");
        new Thread(() -> {
            final String out = RootShell.runGameMode(MainActivity.this, args);
            runOnUiThread(() -> {
                appendLog(out + "\n");
                refreshStatus();
            });
        }).start();
    }
    private void refreshStatus() {
        new Thread(() -> {
            final String temp = RootShell.readTemp();
            final String gov = RootShell.readGovernor();
            runOnUiThread(() -> tvStatus.setText(
                    "อุณหภูมิ: " + temp + " °C\nCPU governor: " + gov
                            + "\nชิปเป้าหมาย: Helio G96 (MT6781) — Redmi Note 11s"));
        }).start();
    }
    private void appendLog(String s) {
        tvLog.append(s);
    }
    private void startFloating() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            Toast.makeText(this, "ต้องเปิดสิทธิ์ 'แสดงทับแอปอื่น' ก่อน", Toast.LENGTH_LONG).show();
            Intent intent = new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:" + getPackageName()));
            startActivity(intent);
            return;
        }
        Intent intent = new Intent(this, FloatingService.class);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent);
        } else {
            startService(intent);
        }
        Toast.makeText(this, "เปิดเมนูลอยแล้ว — กลับไปเล่นเกมได้เลย", Toast.LENGTH_SHORT).show();
    }
    private void stopFloating() {
        stopService(new Intent(this, FloatingService.class));
        Toast.makeText(this, "ปิดเมนูลอยแล้ว", Toast.LENGTH_SHORT).show();
    }
}
