package cn.com.loshop.zhongyu_toolbox

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * 只暴露运行时所在目录。
 *
 * Go 运行时以 `libzytbhost.so` 的形式打进 jniLibs，系统会把它解压到
 * nativeLibraryDir；Dart 直接从该目录启动进程，不需要 JNI 或 channel 转发。
 */
object RuntimeInfoBridge {
    fun register(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, "zytb/runtime_info").setMethodCallHandler { call, result ->
            when (call.method) {
                "nativeLibraryDir" -> result.success(context.applicationInfo.nativeLibraryDir)
                else -> result.notImplemented()
            }
        }
    }
}
