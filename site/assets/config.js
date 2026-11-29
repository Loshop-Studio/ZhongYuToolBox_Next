// 下载与「发布页」链接指向的仓库：发布流程部署时会覆盖这个文件。
// 首次部署指向 GitHub Releases（立刻可用），Gitea 传完后再部署一次切到这里。
globalThis.ZytbSiteConfig = {
  releases: 'https://git.loshop.com.cn/LoshopStudio/ToolboxRelease',
};
