'use strict';

/**
 * 一个“普通 npm 包”形态的插件示例。
 *
 * 开发者只需要：写一个函数组件 -> mount() -> npm pack 发布。
 * 没有字节码编译，没有 Flutter/EVC bindings，没有 requestId 轮询。
 */

const { mount, ui, useState, useEffect, host } = require('zytb-plugin');

const {
  Scaffold,
  Column,
  Row,
  Text,
  TextField,
  FilledButton,
  Divider,
  Card,
  Padding,
} = ui;

function Home(ctx) {
  const [count, setCount] = useState(0);
  const [name, setName] = useState('');
  const [status, setStatus] = useState('还没请求');
  const [busy, setBusy] = useState(false);
  const [stored, setStored] = useState('');

  // 组件挂载后读取一次宿主提供的插件私有存储。
  useEffect(() => {
    host.storage.get('last-run').then((value) => {
      setStored(value == null ? '' : String(value));
    });
  }, []);

  useEffect(() => {
    host.storage.set('last-run', new Date().toISOString());
  }, []);

  async function loadProfile() {
    setBusy(true);
    setStatus('请求中…');
    try {
      const response = await host.http({
        method: 'GET',
        path: '/api/services/app/User/GetInfoAsync',
      });
      const payload =
        typeof response.json === 'string'
          ? JSON.parse(response.json)
          : response.json;
      const userName =
        payload && payload.result ? payload.result.userName : null;
      setStatus(`HTTP ${response.status} → ${userName || '没有 userName'}`);
    } catch (error) {
      setStatus(`失败：${error.message}`);
    } finally {
      setBusy(false);
    }
  }

  return Scaffold(
    { title: 'JS 插件示例' },
    Column(
      { padding: 16, gap: 12 },
      Text({ text: `你好，${ctx.host.displayName || '同学'}` }),
      Text({ text: `当前账号：${ctx.host.username || '未登录'}` }),
      Text({ text: `来源位置：${ctx.page.context.posId || '未知'}` }),
      Divider(),
      Card(
        { padding: 12 },
        Text({ text: `点击次数：${count}`, fontSize: 18 }),
      ),
      Row(
        { gap: 8 },
        FilledButton({
          label: '加一',
          onPress: () => setCount(count + 1),
        }),
        FilledButton({
          label: '归零',
          onPress: () => setCount(0),
        }),
      ),
      TextField({
        key: 'name',
        label: '输入点什么',
        hint: '内容会实时回显',
        onChange: setName,
      }),
      Text({ text: `你输入了：${name}` }),
      Divider(),
      FilledButton({
        label: busy ? '请求中…' : '调用宿主 HTTP',
        onPress: loadProfile,
        disabled: busy,
      }),
      Text({ text: status }),
      Text({ text: stored ? `上次运行：${stored}` : '还没有运行记录' }),
    ),
  );
}

mount(Home);

module.exports = { Home };
