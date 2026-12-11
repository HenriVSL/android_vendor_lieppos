package com.lieppos.tinyscreen;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.hardware.input.InputManager;
import android.util.Log;
import android.view.InputDevice;

/**
 * One-shot sub-screen power saver. At boot it connects to the tinylcd HIDL HAL
 * and powers the sub-screen off, and disables the sub-screen's touch panel
 * (hyn_ts) so its touches do not reach the main display. No persistent
 * service, no rendering, no settings.
 */
public class BootReceiver extends BroadcastReceiver {

    private static final String TAG = "TinyScreenSaver";

    /** Input device name of the rear (sub-screen) touch panel, Hynitron CO5300. */
    private static final String SUB_SCREEN_TOUCH = "hyn_ts";

    @Override
    public void onReceive(Context context, Intent intent) {
        final String action = intent.getAction();
        if (!Intent.ACTION_LOCKED_BOOT_COMPLETED.equals(action)
                && !Intent.ACTION_BOOT_COMPLETED.equals(action)) {
            return;
        }
        disableSubScreenTouch(context);

        // HAL transactions are blocking binder calls; run off the main thread.
        final PendingResult result = goAsync();
        new Thread(() -> {
            try {
                TinyLcdHal hal = new TinyLcdHal();
                if (hal.connect()) {
                    hal.powerOff();
                } else {
                    Log.w(TAG, "tinylcd HAL unavailable; sub-screen left untouched");
                }
            } catch (Throwable t) {
                Log.e(TAG, "power-off failed", t);
            } finally {
                result.finish();
            }
        }, "tinyscreen-poweroff").start();
    }

    /**
     * Without this, the rear panel is an ordinary touchscreen to Android and
     * its touches land on the main display. Disabling the input device in
     * InputManager drops its events; it lasts until the next boot.
     */
    private static void disableSubScreenTouch(Context context) {
        try {
            InputManager im = context.getSystemService(InputManager.class);
            for (int id : im.getInputDeviceIds()) {
                InputDevice dev = im.getInputDevice(id);
                if (dev != null && SUB_SCREEN_TOUCH.equals(dev.getName())) {
                    im.disableInputDevice(id);
                    Log.i(TAG, "Sub-screen touch (" + SUB_SCREEN_TOUCH + ", id " + id
                            + ") disabled");
                    return;
                }
            }
            Log.w(TAG, "Sub-screen touch " + SUB_SCREEN_TOUCH + " not found");
        } catch (Throwable t) {
            Log.e(TAG, "disabling sub-screen touch failed", t);
        }
    }
}
