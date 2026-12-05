'use strict';

const { mount, ui, useState, host } = require('zytb-plugin');

const { Scaffold, Column, Text, FilledButton, Card } = ui;

function Home(ctx) {
  const [count, setCount] = useState(0);

  async function sayHello() {
    await host.toast(`你好，${ctx.host.displayName || '同学'}`);
  }

  return Scaffold(
    { title: '插件模板' },
    Column(
      { padding: 16, gap: 12 },
      Text({ text: '改 src/index.js，然后 npm run pack。', role: 'bodyMedium' }),
      Card({ variant: 'filled', padding: 16 },
        Text({ text: `点击次数：${count}`, role: 'headlineSmall' })),
      FilledButton({ label: '加一', onPress: () => setCount(count + 1) }),
      FilledButton({ label: '调用宿主 toast', variant: 'tonal', onPress: sayHello })
    )
  );
}

mount(Home);

module.exports = { Home };
