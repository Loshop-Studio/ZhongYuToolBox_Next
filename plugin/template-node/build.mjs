import { build } from 'esbuild';

// 把插件打成单文件：宿主安装时不需要跑 npm install。
// zytb-plugin 由宿主运行时提供，必须 external 掉。
await build({
  entryPoints: ['src/index.js'],
  outfile: 'dist/index.js',
  bundle: true,
  platform: 'node',
  format: 'cjs',
  target: 'node18',
  external: ['zytb-plugin'],
  legalComments: 'none',
});

console.log('built dist/index.js');
