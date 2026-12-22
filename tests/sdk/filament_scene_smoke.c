#include "kinemium.h"

#include <stdio.h>

int main(void) {
    Kinemium_Context *context = Kinemium_CreateHeadlessRenderer(64, 64, KINEMIUM_MODE_EDITOR);
    if (context == NULL) {
        fprintf(stderr, "Kinemium_CreateHeadlessRenderer failed\n");
        return 1;
    }

    void *scene = Kinemium_GetFilamentScene(context);
    if (scene == NULL) {
        fprintf(stderr, "Kinemium_GetFilamentScene returned NULL for a renderer context\n");
        Kinemium_Destroy(context);
        return 2;
    }

    printf("PASS Filament scene accessor: %p\n", scene);
    Kinemium_Destroy(context);
    return 0;
}
