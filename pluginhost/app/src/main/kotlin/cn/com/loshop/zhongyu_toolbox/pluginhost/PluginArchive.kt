package cn.com.loshop.zhongyu_toolbox.pluginhost

import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.util.zip.ZipInputStream

/**
 * 插件包解压与 ABI 选择。
 *
 * 包结构约定：
 *   manifest.json
 *   bin/<abi>/plugin          （Android）
 *   bin/windows-amd64/plugin.exe（Windows，宿主不用）
 */
object PluginArchive {
    private const val MAX_TOTAL_BYTES = 256L * 1024 * 1024
    private const val MAX_ENTRIES = 4000

    data class Extracted(val root: File, val binary: File)

    fun extract(packageZip: InputStream, workDir: File): Extracted {
        workDir.mkdirs()
        val root = File(workDir, "plugin")
        root.mkdirs()
        val rootPath = root.canonicalPath
        var total = 0L
        var entries = 0

        ZipInputStream(BufferedInputStream(packageZip)).use { zip ->
            while (true) {
                val entry = zip.nextEntry ?: break
                entries += 1
                require(entries <= MAX_ENTRIES) { "插件包文件过多" }

                val name = entry.name.replace('\\', '/')
                require(name.isNotEmpty()) { "插件包存在空文件名" }
                require(!name.startsWith("/")) { "插件包存在绝对路径：$name" }
                require(!name.split('/').contains("..")) { "插件包存在非法路径：$name" }

                val output = File(root, name)
                val canonical = output.canonicalPath
                require(
                    canonical == rootPath || canonical.startsWith(rootPath + File.separator)
                ) { "插件包存在越界路径：$name" }

                if (entry.isDirectory) {
                    output.mkdirs()
                    continue
                }
                output.parentFile?.mkdirs()
                BufferedOutputStream(FileOutputStream(output)).use { sink ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = zip.read(buffer)
                        if (read < 0) break
                        total += read
                        require(total <= MAX_TOTAL_BYTES) { "插件包解压后超过 256MB" }
                        sink.write(buffer, 0, read)
                    }
                }
            }
        }

        val binary = pickBinary(root)
            ?: throw IllegalArgumentException(
                "插件包缺少当前 ABI 的可执行文件（支持：${android.os.Build.SUPPORTED_ABIS.joinToString()}）"
            )
        return Extracted(root, binary)
    }

    private fun pickBinary(root: File): File? {
        for (abi in android.os.Build.SUPPORTED_ABIS) {
            val candidate = File(root, "bin/$abi/plugin")
            if (candidate.isFile) return candidate
        }
        return null
    }
}
