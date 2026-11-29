# PPT 预览内置前端资源

`assets/pptx` 下的两个文件用于在 WebView 里渲染 `.pptx` 课件，均从 npm 包中原样复制，未做修改。

| 文件 | 来源 | 版本 | 许可 |
| --- | --- | --- | --- |
| `vue.global.prod.js` | [vue](https://www.npmjs.com/package/vue) `dist/vue.global.prod.js` | 3.5.41 | MIT |
| `vue-office-pptx.umd.js` | [@vue-office/pptx](https://www.npmjs.com/package/@vue-office/pptx) `lib/v3/vue-office-pptx.umd.js` | 1.0.1 | MIT |

`vue-office-pptx.umd.js` 内置了 [pptx-preview](https://www.npmjs.com/package/pptx-preview)（ISC）作为渲染引擎，
并随包带入 JSZip（MIT）、lodash（MIT）、uuid（MIT）、ECharts（Apache-2.0）等依赖。npm 包可以免费用于个人与商业项目。

页面加载顺序（见 `lib/features/study/pptx_preview_server.dart`）：

1. `vue.global.prod.js` 暴露全局 `Vue`；
2. 把 `Vue` 同时挂成 `VueDemi`，并补齐 `process.env.NODE_ENV`，供 UMD 包初始化；
3. `vue-office-pptx.umd.js` 暴露全局组件 `vue-office-pptx`；
4. `viewer.js` 读取本地服务提供的 `file.pptx`，交给组件渲染。

升级时同步替换两个文件，并核对 `viewer.js` 里用到的组件属性（`src` / `options` / `rendered` / `error`）与全局变量名。

## MIT License (Vue.js)

Copyright (c) 2013-present, Yuxi (Evan) You

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## MIT License (@vue-office/pptx)

Copyright (c) 501351981

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## ISC License (pptx-preview)

Copyright (c) 501351981

Permission to use, copy, modify, and/or distribute this software for any
purpose with or without fee is hereby granted, provided that the above
copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH
REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY
AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT,
INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM
LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR
OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
PERFORMANCE OF THIS SOFTWARE.
