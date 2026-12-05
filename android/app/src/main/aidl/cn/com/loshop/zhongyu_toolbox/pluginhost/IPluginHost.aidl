package cn.com.loshop.zhongyu_toolbox.pluginhost;

import android.os.ParcelFileDescriptor;

/**
 * 主 App 与插件主机之间的唯一入口。
 *
 * openSession 只负责“收包 + 起进程 + 建管道”，返回 TCP 端口和一次性 token；
 * 之后的 NDJSON 由主 App 直接和插件进程通信，插件主机不解析内容。
 */
interface IPluginHost {
    String openSession(in ParcelFileDescriptor packageZip, in String[] args);
    void closeSession(String sessionId);
    boolean ping();
}
