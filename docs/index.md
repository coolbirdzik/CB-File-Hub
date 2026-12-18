## Quick Links

- **Overview**
  - `overview/01-project-brief.md`
- **Guides**
  - `guides/01-ai-technical-guide.md`
  - `guides/02-microsoft-store-submission-guide.md`
  - `guides/03-privacy-policy.md`
  - [Installation](guides/04-installation.md) — Windows, macOS, Linux, and Android
  - `contributing/01-contribution-guide.md`
  - `contributing/02-coding-standards.md`
  - `contributing/03-release-guide.md`
  - [Development setup](contributing/04-development-setup.md) — Toolchains, builds, tests, and screenshot automation
  - `quality/01-testing-strategy.md`
  - `quality/02-e2e-desktop-integration.md` — Desktop E2E (one build/launch, affected suites, reports, CI/release)
  - [Test performance](quality/04-test-performance.md) — Measured Windows Navigation timings before/after the harness update
  - [Rust benchmarks](quality/03-rust-benchmarks.md) — Measured acceleration, raw samples, and reproduction commands
- **Technical**
  - `technical/index.md`
- **Agent Graph**
  - `agent/index.md` — Source-linked architecture, feature, state, native-contract, and verification graphs
- **Features**
  - `features/01-file-browser-grid-preview.md`
  - `features/02-keyboard-shortcuts.md` - Keyboard shortcuts guide
  - `features/03-sidebar-pinning-and-workspace.md` - Sidebar pinning and workspace restore
  - `features/04-split-pane-view.md`
  - `features/05-ai-agent.md` - AI Agent chat, providers, tools, approval, and side panel
  - `features/06-tag-management.md`
  - `features/07-tab-inactive-management.md` — Auto-suspend idle tabs to reclaim RAM
  - `features/08-cloud-backup-sync.md` — Backup/restore settings and tags via Google Drive, Dropbox or OneDrive
  - `features/09-app-updates.md` — In-app updates: GitHub download for MSI/portable/DMG, Microsoft Store and Google Play APIs
  - `features/11-desktop-tab-windows.md` — Chrome-style tab tear-off and merge between windows (Windows)
  - [Lossless video cutting](features/11-lossless-video-cut.md) — Player ranges, separate/joined exports, Rust subprocess jobs and Dart fallback
  - [Meta Quest 3 build](features/13-meta-quest.md) — Horizon OS panel app, Store manifest, immersive 180/360/3D VR player
- **UI Patterns**
  - `ui-patterns/01-operation-progress.md`
  - `ui-patterns/02-file-folder-listing.md`
  - `ui-patterns/03-skeleton-loading.md`
  - `ui-patterns/04-tree-view.md` — Generic tree view component + tag/file/network integrations
  - `ui-patterns/05-scroll-optimizations.md` — Scroll velocity tracking + Ctrl+scroll zoom
  - `ui-patterns/06-design-system.md` — CoolBird tokens + primitives replacing Material defaults
- **Coding Rules**
  - `coding-rules/01-theme-styling-guide.md`
  - `coding-rules/02-i18n-internationalization-guide.md`
- **Troubleshooting**
  - `troubleshooting/01-index.md`
  - `troubleshooting/02-android-smb-vlc-no-render.md`

Each document is short and focused. Coding agents should start with
`agent/index.md`; human-oriented background remains under `technical/` and
`features/`.
