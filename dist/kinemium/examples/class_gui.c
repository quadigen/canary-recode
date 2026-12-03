#include "kinemium.h"
#include <stddef.h>

static uint32_t meter_render(Kinemium_Context *context, Kinemium_Handle instance,
                             void *native_data, Kinemium_GuiCanvas *canvas) {
    (void)native_data;
    float width = 0.0f, height = 0.0f;
    if (!Kinemium_GuiGetSize(canvas, &width, &height)) return 0;
    Kinemium_GuiDrawRoundRect(canvas, 0, 0, width, height, 9, 25, 28, 38, 255, 0);
    Kinemium_GuiDrawRoundRect(canvas, 12, height * 0.5f - 5, width - 24, 10,
                              5, 54, 59, 75, 255, 0);
    Kinemium_GuiDrawRoundRect(canvas, 12, height * 0.5f - 5, (width - 24) * 0.68f, 10,
                              5, 93, 190, 130, 255, 0);
    Kinemium_GuiDrawCircle(canvas, 12 + (width - 24) * 0.68f, height * 0.5f,
                           7, 220, 245, 230, 255, 0);
    Kinemium_GuiDrawText(canvas, "Kinemium meter", 12, 22, 14, 235, 238, 245, 255);
    (void)context;
    (void)instance;
    return 0; /* Invalidate the handle when your custom state changes. */
}

bool Kinemium_RegisterMeterClass(Kinemium_Context *context) {
    Kinemium_ClassDesc meter = Kinemium_Class("NativeMeter", "GuiObject", 0);
    meter.on_render = meter_render;
    return Kinemium_RegisterClass(context, &meter);
}
