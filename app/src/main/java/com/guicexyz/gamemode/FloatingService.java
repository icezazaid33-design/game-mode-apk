package com.guicexyz.gamemode;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Intent;
import android.graphics.PixelFormat;
import android.os.Build;
import android.os.IBinder;
import android.view.Gravity;
import android.view.LayoutInflater;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.TextView;
import android.widget.Toast;
public class FloatingService extends Service {
    private static final String CHANNEL_ID = "game_mode_float";
    private static final int NOTIF_ID = 1;
    private WindowManager windowManager;
    private View floatButton;
    private View floatMenu;
    private WindowManager.LayoutParams buttonParams;
    private WindowManager.LayoutParams menuParams;
    private TextView tvMenuStatus;
    @Override
    public void onCreate() {
        super.onCreate();
        windowManager = (WindowManager) getSystemService(WINDOW_SERVICE);
        createNotificationChannel();
        Notification notif = new Notification.Builder(this, CHANNEL_ID)
                .setContentTitle("Game Mode — เมนูลอยเปิดอยู่")
                .setContentText("กดปุ่มที่ลอยอยู่เพื่อเปิดเมนู")
                .setSmallIcon(R.drawable.ic_game)
                .build();
        startForeground(NOTIF_ID, notif);
        LayoutInflater inflater = LayoutInflater.from(this);
        floatButton = inflater.inflate(R.layout.floating_button, null);
        floatMenu = inflater.inflate(R.layout.floating_menu, null);
        tvMenuStatus = floatMenu.findViewById(R.id.tvMenuStatus);
        int overlayType;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            overlayType = WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY;
        } else {
            overlayType = WindowManager.LayoutParams.TYPE_PHONE;
        }
        buttonParams = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                overlayType,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT);
        buttonParams.gravity = Gravity.TOP | Gravity.START;
        buttonParams.x = 20;
        buttonParams.y = 300;
        menuParams = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                overlayType,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT);
        menuParams.gravity = Gravity.TOP | Gravity.START;
        menuParams.x = 20;
        menuParams.y = 400;
        floatButton.setOnTouchListener(new View.OnTouchListener() {
            private int initialX;
            private int initialY;
            private float initialTouchX;
            private float initialTouchY;
            private long downTime;
            @Override
            public boolean onTouch(View v, MotionEvent event) {
                switch (event.getAction()) {
                    case MotionEvent.ACTION_DOWN:
                        downTime = System.currentTimeMillis();
                        initialX = buttonParams.x;
                        initialY = buttonParams.y;
                        initialTouchX = event.getRawX();
                        initialTouchY = event.getRawY();
                        return true;
                    case MotionEvent.ACTION_MOVE:
                        buttonParams.x = initialX + (int) (event.getRawX() - initialTouchX);
                        buttonParams.y = initialY + (int) (event.getRawY() - initialTouchY);
                        windowManager.updateViewLayout(floatButton, buttonParams);
                        if (floatMenu.getParent() != null) {
                            menuParams.x = buttonParams.x;
                            menuParams.y = buttonParams.y + 140;
                            windowManager.updateViewLayout(floatMenu, menuParams);
                        }
                        return true;
                    case MotionEvent.ACTION_UP:
                        if (System.currentTimeMillis() - downTime < 200) {
                            toggleMenu();
                        }
                        return true;
                }
                return false;
            }
        });
        Button btnOn = floatMenu.findViewById(R.id.btnFloatOn);
        Button btnOff = floatMenu.findViewById(R.id.btnFloatOff);
        Button btnBoost = floatMenu.findViewById(R.id.btnFloatBoost);
        Button btnTemp = floatMenu.findViewById(R.id.btnFloatTemp);
        Button btnClose = floatMenu.findViewById(R.id.btnFloatClose);
        btnOn.setOnClickListener(v -> runGameMode("on", "เปิดโหมดเกมแล้ว"));
        btnOff.setOnClickListener(v -> runGameMode("off", "ปิดโหมดเกมแล้ว"));
        btnBoost.setOnClickListener(v -> runGameMode("boost", "บูสต์แล้ว"));
        btnTemp.setOnClickListener(v -> refreshMenuStatus());
        btnClose.setOnClickListener(v -> stopSelf());
        windowManager.addView(floatButton, buttonParams);
    }
    private void toggleMenu() {
        if (floatMenu.getParent() != null) {
            windowManager.removeView(floatMenu);
        } else {
            menuParams.x = buttonParams.x;
            menuParams.y = buttonParams.y + 140;
            windowManager.addView(floatMenu, menuParams);
            refreshMenuStatus();
        }
    }
    private void refreshMenuStatus() {
        new Thread(() -> {
            final String temp = RootShell.readTemp();
            final String gov = RootShell.readGovernor();
            if (tvMenuStatus != null) {
                tvMenuStatus.post(() -> tvMenuStatus.setText(
                        "อุณหภูมิ " + temp + " °C\nCPU: " + gov));
            }
        }).start();
    }
    private void runGameMode(final String args, final String doneMsg) {
        new Thread(() -> {
            RootShell.runGameMode(FloatingService.this, args);
            refreshMenuStatus();
            tvMenuStatus.post(() -> Toast.makeText(FloatingService.this,
                    doneMsg, Toast.LENGTH_SHORT).show());
        }).start();
    }
    private void createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel ch = new NotificationChannel(
                    CHANNEL_ID, "Game Mode", NotificationManager.IMPORTANCE_LOW);
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm != null) nm.createNotificationChannel(ch);
        }
    }
    @Override
    public void onDestroy() {
        super.onDestroy();
        try {
            if (floatButton != null && floatButton.getParent() != null) {
                windowManager.removeView(floatButton);
            }
        } catch (Exception ignored) {
        }
        try {
            if (floatMenu != null && floatMenu.getParent() != null) {
                windowManager.removeView(floatMenu);
            }
        } catch (Exception ignored) {
        }
    }
    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}
