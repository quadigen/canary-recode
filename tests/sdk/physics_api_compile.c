#include "kinemium.h"
#include "kinemium_runtime.h"
#include "kinemium_plugin.h"

/* Compile-only ABI coverage for the native 2D/3D physics surface and plugin descriptor. */
static bool plugin_start(Kinemium_Context *context) {
    (void)context;
    return true;
}
static const Kinemium_PluginDesc plugin_descriptor = {
    sizeof(Kinemium_PluginDesc),
    KINEMIUM_PLUGIN_ABI_MAJOR,
    KINEMIUM_PLUGIN_ABI_MINOR,
    "physics-backend-compile-check",
    plugin_start,
    NULL,
    NULL
};
static void on_touch(Kinemium_Context *context, void *user_data,
                     uint32_t argument_count, const Kinemium_Value *arguments) {
    (void)context;
    (void)user_data;
    if (argument_count > 0 && arguments &&
        arguments[0].kind == KINEMIUM_VALUE_INSTANCE) {
        Kinemium_Handle other_part = arguments[0].instance;
        (void)other_part;
    }
}

void kinemium_physics_sdk_compile_check(Kinemium_Context *context,
                                        Kinemium_Handle part,
                                        Kinemium_Handle trigger,
                                        Kinemium_Runtime *runtime) {
    (void)plugin_descriptor;
    Kinemium_Vector3 velocity3 = {0};
    Kinemium_Vector2 velocity2 = {0};
    Kinemium_RaycastHit hit2 = {0};
    Kinemium_RaycastHit2D hit2d = {0};
    Kinemium_Physics2DTransform transform = {0};
    double angular = 0.0;

    (void)Kinemium_PhysicsGetLinearVelocity(context, part, &velocity3);
    (void)Kinemium_PhysicsSetLinearVelocity(context, part, velocity3);
    (void)Kinemium_PhysicsGetAngularVelocity(context, part, &velocity3);
    (void)Kinemium_PhysicsSetAngularVelocity(context, part, velocity3);
    (void)Kinemium_PhysicsGetPartMass(context, part, &angular);
    (void)Kinemium_PhysicsGetVelocityAtPosition(context, part, velocity3, &velocity3);
    (void)Kinemium_PhysicsApplyImpulseAtPosition(context, part, velocity3, velocity3);
    (void)Kinemium_Raycast(context, velocity3, velocity3, &hit2);
    (void)Kinemium_PhysicsConnectTouched(context, part, on_touch, NULL, false);
    (void)Kinemium_PhysicsFireTouched(context, part, trigger);

    (void)Kinemium_Physics2DGetGravity(context, &velocity2);
    (void)Kinemium_Physics2DSetGravity(context, velocity2);
    (void)Kinemium_Physics2DGetLinearVelocity(context, part, &velocity2);
    (void)Kinemium_Physics2DSetLinearVelocity(context, part, velocity2);
    (void)Kinemium_Physics2DGetAngularVelocity(context, part, &angular);
    (void)Kinemium_Physics2DSetAngularVelocity(context, part, angular);
    (void)Kinemium_Physics2DApplyImpulse(context, part, velocity2);
    (void)Kinemium_Physics2DApplyAngularImpulse(context, part, angular);
    (void)Kinemium_Physics2DGetTransform(context, part, &transform);
    (void)Kinemium_Physics2DSetTransform(context, part, transform);
    (void)Kinemium_Physics2DRaycast(context, velocity2, velocity2, &hit2d);
    (void)Kinemium_Physics2DGetTouchingPartCount(context, trigger);
    (void)Kinemium_Physics2DGetTouchingPartAt(context, trigger, 0);
    (void)Kinemium_Physics2DConnectTouched(context, trigger, on_touch, NULL, false);
    (void)Kinemium_Physics2DConnectTouchEnded(context, trigger, on_touch, NULL, false);

    if (runtime) {
        (void)runtime->PhysicsConnectTouched;
        (void)runtime->Physics2DGetGravity;
        (void)runtime->Physics2DRaycast;
        (void)runtime->Physics2DConnectTouched;
        (void)runtime->Physics2DConnectTouchEnded;
    }
}


static void backend_step(Kinemium_Context *context, void *user_data,
                         Kinemium_Handle workspace, double delta_seconds,
                         double gravity) {
    (void)context; (void)user_data; (void)workspace;
    (void)delta_seconds; (void)gravity;
}
static bool backend_get_velocity(Kinemium_Context *context, void *user_data,
                                 Kinemium_Handle part, Kinemium_Vector3 *output) {
    (void)context; (void)user_data; (void)part; *output = (Kinemium_Vector3){0};
    return true;
}
static bool backend_set_velocity(Kinemium_Context *context, void *user_data,
                                 Kinemium_Handle part, const Kinemium_Vector3 *value) {
    (void)context; (void)user_data; (void)part; (void)value; return true;
}
static bool backend_get_mass(Kinemium_Context *context, void *user_data,
                             Kinemium_Handle part, double *output) {
    (void)context; (void)user_data; (void)part; *output = 1.0; return true;
}
static bool backend_apply_impulse(Kinemium_Context *context, void *user_data,
                                  Kinemium_Handle part, const Kinemium_Vector3 *impulse) {
    (void)context; (void)user_data; (void)part; (void)impulse; return true;
}
static bool backend_apply_impulse_at_position(Kinemium_Context *context, void *user_data,
                                              Kinemium_Handle part, const Kinemium_Vector3 *impulse,
                                              const Kinemium_Vector3 *position) {
    (void)context; (void)user_data; (void)part; (void)impulse; (void)position; return true;
}
static bool backend_can_collide(Kinemium_Context *context, void *user_data,
                                Kinemium_Handle part, Kinemium_Handle other) {
    (void)context; (void)user_data; (void)part; (void)other; return true;
}
static bool backend_raycast(Kinemium_Context *context, void *user_data,
                            const Kinemium_Vector3 *origin, const Kinemium_Vector3 *direction,
                            Kinemium_RaycastHit *output) {
    (void)context; (void)user_data; (void)origin; (void)direction; (void)output; return false;
}
static void backend_step_constraint(Kinemium_Context *context, void *user_data,
                                    Kinemium_Handle constraint,
                                    Kinemium_Handle workspace, double delta_seconds) {
    (void)context; (void)user_data; (void)constraint; (void)workspace; (void)delta_seconds;
}

void kinemium_custom_physics_backend_compile_check(Kinemium_Context *context,
                                                   Kinemium_Handle part,
                                                   Kinemium_Runtime *runtime) {
    Kinemium_PhysicsBackend backend = {0};
    backend.size = sizeof(backend);
    backend.version = KINEMIUM_PHYSICS_BACKEND_VERSION_2;
    backend.step = backend_step;
    backend.step_constraint = backend_step_constraint;
    backend.get_linear_velocity = backend_get_velocity;
    backend.set_linear_velocity = backend_set_velocity;
    backend.get_angular_velocity = backend_get_velocity;
    backend.set_angular_velocity = backend_set_velocity;
    backend.get_mass = backend_get_mass;
    backend.apply_impulse = backend_apply_impulse;
    backend.apply_angular_impulse = backend_apply_impulse;
    backend.apply_impulse_at_position = backend_apply_impulse_at_position;
    backend.can_collide_with = backend_can_collide;
    backend.raycast = backend_raycast;
    (void)Kinemium_PhysicsSetBackend(context, &backend);
    (void)Kinemium_PhysicsHasBackend(context);
    (void)Kinemium_PhysicsClearBackend(context);
    if (runtime) {
        (void)runtime->PhysicsSetBackend;
        (void)runtime->PhysicsClearBackend;
        (void)runtime->PhysicsHasBackend;
        (void)runtime->PhysicsFireTouched;
    }
    (void)part;
}
