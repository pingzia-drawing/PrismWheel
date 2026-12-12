# PrismWheel 零费用静态社区模板库脚手架（方案 1）

本目录提供一套可直接推送到 GitHub / Cloudflare Pages / Gitee 的 **$0 服务器费用** 社区模板仓库模板。

## 如何使用（3 步上线属于你的 PrismWheel 社区）

1. 在 GitHub 新建一个公开仓库（例如 `prismwheel-templates`），将本目录内容推送上去。
2. 获取 `index.json` 的静态直链，例如：
   - GitHub Raw：`https://raw.githubusercontent.com/<你的用户名>/prismwheel-templates/main/index.json`
   - 或开启 Cloudflare Pages / jsDelivr 免费 CDN 加速国内访问。
3. 在 PrismWheel 设置中点击左侧 **`+ → 🌐 浏览社区模板...`**，将该 URL 填入顶部「自定义静态 JSON 社区源 URL」并点击 **同步源**，即可实时拉取社区模板。

## 投稿与安全规范
- 在 PrismWheel 编排器中点击底部「分享」按钮即可复制标准 `CommunityTemplate` JSON，提交 Pull Request 追加到 `index.json` 的 `templates` 数组中。
- 仓库内置的 `.github/workflows/validate.yml` 会自动运行 `validate_templates.py` 校验 JSON Schema，并默认**拒绝含 `runShellCommand` 的高风险投稿**，从源头保护社区用户安全。
