package dev.kinemium.crashsmoke;

import android.app.Activity;
import android.os.Bundle;
import android.util.Log;
import java.io.File;

                                                                             
                                                                              
                  
public class CrashActivity extends Activity {
    static {
        System.loadLibrary("main");
    }

    private static native boolean install(String dsn, String database);
    private static native void crash();

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        String dsn = getIntent().getStringExtra("dsn");
        File database = new File(getFilesDir(), "Crashpad");
        boolean installed = install(dsn == null ? "" : dsn, database.getAbsolutePath());
        Log.i("KineCrashSmoke", "installed=" + installed);
        if (installed && !getIntent().getBooleanExtra("no_crash", false)) {
            crash();
        }
    }
}
