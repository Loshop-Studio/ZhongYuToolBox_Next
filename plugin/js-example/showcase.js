'use strict';

/**
 * MD3 展示页：证明声明式桥不仅能显示文本，也能组合出
 * 渐变卡片、分段控件、导航栏、FAB、Chip、进度条、列表行这一整套
 * Material 3 界面 —— 因为底下物化的就是真正的 Flutter Widget。
 */

const { mount, ui, useState } = require('zytb-plugin');

const {
  Scaffold,
  AppBar,
  ListView,
  Container,
  Column,
  Row,
  Text,
  Card,
  ListTile,
  IconButton,
  Badge,
  Chip,
  SegmentedButton,
  NavigationBar,
  FilledButton,
  LinearProgressIndicator,
  Divider,
  SizedBox,
  Expanded,
  Wrap,
  Icon,
  Switch,
  FloatingActionButton,
} = ui;

function Showcase(ctx) {
  const [tab, setTab] = useState(0);
  const [nav, setNav] = useState(1);
  const [autoTheme, setAutoTheme] = useState(true);

  return Scaffold(
    {
      background: 'surface',
      appBar: AppBar(
        { title: '插件工作台' },
        Badge(
          { label: '3' },
          IconButton({ icon: 'notifications', tooltip: '通知' })
        ),
        IconButton({ icon: 'more_vert', tooltip: '更多' })
      ),
    },
    ListView({ padding: [16, 8, 16, 96] },
      // 渐变 Hero 卡：颜色全部用语义 token，跟随宿主主题。
      Container(
        {
          gradient: {
            colors: ['primary', 'secondary', 'tertiary'],
            begin: 'topLeft',
            end: 'bottomRight',
          },
          borderRadius: 28,
          padding: 20,
          margin: [0, 8, 0, 16],
          shadow: [{ color: 'primary', blur: 28, dy: 12 }],
        },
        Column(
          { crossAxisAlignment: 'start', gap: 10 },
          Row(
            { gap: 10 },
            Container(
              {
                width: 44,
                height: 44,
                borderRadius: 14,
                color: 'onPrimary',
                alignment: 'center',
              },
              Icon({ name: 'extension', color: 'primary', size: 24 })
            ),
            Column(
              { crossAxisAlignment: 'start', gap: 2 },
              Text({ text: '插件工作台', role: 'titleMedium', color: 'onPrimary' }),
              Text({
                text: '已安装 12 个 · 3 个可更新',
                role: 'bodySmall',
                color: 'onPrimary',
              })
            )
          ),
          Text({
            text: `下午好，${ctx.host.displayName || '同学'}`,
            role: 'headlineSmall',
            color: 'onPrimary',
          }),
          Text({
            text: '用 JS 写界面，发布成 npm 包，安装即用。',
            role: 'bodyMedium',
            color: 'onPrimary',
          }),
          SizedBox({ height: 4 }),
          Row(
            { gap: 8 },
            FilledButton({
              label: '查看更新',
              variant: 'tonal',
              onPress: () => setTab(2),
            })
          )
        )
      ),

      SegmentedButton({
        options: ['全部', '已安装', '可更新'],
        selected: tab,
        onSelect: setTab,
      }),
      SizedBox({ height: 16 }),

      Row(
        { gap: 12 },
        Expanded(
          {},
          Card(
            { variant: 'filled', padding: 14, margin: 0 },
            Column(
              { crossAxisAlignment: 'start', gap: 6 },
              Icon({ name: 'grid_view', color: 'primary' }),
              Text({ text: '12', role: 'headlineSmall' }),
              Text({
                text: '已安装',
                role: 'labelMedium',
                color: 'onSurfaceVariant',
              })
            )
          )
        ),
        Expanded(
          {},
          Card(
            { variant: 'filled', padding: 14, margin: 0 },
            Column(
              { crossAxisAlignment: 'start', gap: 6 },
              Icon({ name: 'update', color: 'secondary' }),
              Text({ text: '3', role: 'headlineSmall' }),
              Text({
                text: '可更新',
                role: 'labelMedium',
                color: 'onSurfaceVariant',
              })
            )
          )
        ),
        Expanded(
          {},
          Card(
            { variant: 'filled', padding: 14, margin: 0 },
            Column(
              { crossAxisAlignment: 'start', gap: 6 },
              Icon({ name: 'palette', color: 'tertiary' }),
              Text({ text: '8', role: 'headlineSmall' }),
              Text({
                text: '启用中',
                role: 'labelMedium',
                color: 'onSurfaceVariant',
              })
            )
          )
        )
      ),
      SizedBox({ height: 20 }),

      Row(
        { mainAxisAlignment: 'spaceBetween' },
        Text({ text: '推荐插件', role: 'titleMedium' }),
        IconButton({ icon: 'tune', tooltip: '筛选' })
      ),
      SizedBox({ height: 4 }),

      Card(
        { variant: 'outlined', padding: 4, margin: [0, 6, 0, 6] },
        ListTile(
          {
            leading: 'code',
            title: '语法高亮',
            subtitle: 'Markdown 代码块 · 1.2 MB',
            onPress: () => setTab(1),
          },
          FilledButton({
            label: '安装',
            variant: 'tonal',
            onPress: () => setTab(2),
          })
        )
      ),
      Card(
        { variant: 'outlined', padding: 4, margin: [0, 6, 0, 6] },
        ListTile(
          {
            leading: 'cloud',
            title: '云笔记导出',
            subtitle: '批量 PNG / PDF · 900 KB',
            onPress: () => setTab(2),
          },
          Chip({ label: '已安装' })
        )
      ),
      Card(
        { variant: 'outlined', padding: 4, margin: [0, 6, 0, 6] },
        ListTile(
          {
            leading: 'fact_check',
            title: '错题重练',
            subtitle: '按知识点生成练习 · 640 KB',
            trailingIcon: 'chevron_right',
            onPress: () => setTab(0),
          }
        )
      ),
      SizedBox({ height: 20 }),

      Card(
        { variant: 'filled', padding: 16, margin: [0, 4, 0, 16] },
        Column(
          { crossAxisAlignment: 'start', gap: 10 },
          Row(
            { mainAxisAlignment: 'spaceBetween' },
            Text({ text: '运行时预热', role: 'titleSmall' }),
            Text({ text: '62%', role: 'labelLarge', color: 'primary' })
          ),
          LinearProgressIndicator({ value: 0.62, height: 6 }),
          Text({
            text: 'Node 运行时已就绪，插件首帧约 100 ms。',
            role: 'bodySmall',
            color: 'onSurfaceVariant',
          })
        )
      ),

      ListTile(
        {
          leading: 'palette',
          title: '跟随宿主主题',
          subtitle: '语义色自动适配深色模式与动态取色',
        },
        Switch({ value: autoTheme, onChange: setAutoTheme })
      ),
      SizedBox({ height: 8 }),
      Wrap(
        { spacing: 8, runSpacing: 8 },
        Chip({ label: '效率', icon: 'build' }),
        Chip({ label: '学习', icon: 'school' }),
        Chip({ label: '外链', icon: 'link' }),
        Chip({ label: '实验性', icon: 'star', onPress: () => setTab(2) })
      ),
      SizedBox({ height: 8 }),
      Divider({ height: 24 }),
      Text({
        text: '以上界面全部由 JS 节点树生成，没有一行宿主专有代码。',
        role: 'bodySmall',
        color: 'onSurfaceVariant',
      })
    ),
    NavigationBar({
      destinations: [
        { icon: 'home', label: '首页' },
        { icon: 'grid_view', label: '插件' },
        { icon: 'person', label: '我的' },
      ],
      selected: nav,
      onSelect: setNav,
    }),
    FloatingActionButton({ icon: 'add', label: '新建插件', onPress: () => setTab(0) })
  );
}

mount(Showcase);

module.exports = { Showcase };
