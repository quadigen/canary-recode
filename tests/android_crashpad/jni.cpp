#include <jni.h>

extern "C" bool Kine_CrashSmoke_Run(const char* dsn, const char* database);
extern "C" void Kine_CrashSmoke_Crash(void);

extern "C" JNIEXPORT jboolean JNICALL
Java_dev_kinemium_crashsmoke_CrashActivity_install(JNIEnv* env, jclass, jstring dsn, jstring database) {
  const char* dsn_utf8 = env->GetStringUTFChars(dsn, nullptr);
  const char* database_utf8 = env->GetStringUTFChars(database, nullptr);
  const bool ok = Kine_CrashSmoke_Run(dsn_utf8, database_utf8);
  env->ReleaseStringUTFChars(dsn, dsn_utf8);
  env->ReleaseStringUTFChars(database, database_utf8);
  return ok;
}

extern "C" JNIEXPORT void JNICALL
Java_dev_kinemium_crashsmoke_CrashActivity_crash(JNIEnv*, jclass) {
  Kine_CrashSmoke_Crash();
}
