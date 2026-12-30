package dev.kinemium.engine;

import android.content.Context;
import android.graphics.Insets;
import android.view.View;
import android.view.WindowInsets;

import org.libsdl.app.SDLActivity;
import org.libsdl.app.SDLSurface;

public class KinemiumSurface extends SDLSurface {
    protected KinemiumSurface(Context context) {
        super(context);
    }

    @Override
    public WindowInsets onApplyWindowInsets(View view, WindowInsets insets) {
        WindowInsets result = super.onApplyWindowInsets(view, insets);
        Insets safe = insets.getInsets(
            WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
        SDLActivity.onNativeInsetsChanged(safe.left, safe.right, safe.top, safe.bottom);
        return result;
    }
}
