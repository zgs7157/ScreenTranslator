package com.zgs7157.screentranslator;

import android.os.Handler;
import android.os.Looper;

/** 服务 → 界面 的状态总线（同进程，轻量）。 */
public final class StatusBus {
    public interface Listener {
        void onStatus(boolean running, String state, String stats, String err);
    }

    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static volatile Listener listener;
    private static volatile boolean running = false;
    private static volatile String state = "";
    private static volatile String stats = "";
    private static volatile String err = "";

    private StatusBus() {}

    public static boolean isRunning() { return running; }

    public static void post(boolean r, String s, String st, String e) {
        running = r;
        state = s == null ? "" : s;
        stats = st == null ? "" : st;
        err = e == null ? "" : e;
        MAIN.post(() -> {
            Listener l = listener;
            if (l != null) l.onStatus(running, state, stats, err);
        });
    }

    public static void bind(Listener l) {
        listener = l;
        MAIN.post(() -> {
            if (listener == l) l.onStatus(running, state, stats, err);
        });
    }

    public static void unbind(Listener l) {
        if (listener == l) listener = null;
    }
}