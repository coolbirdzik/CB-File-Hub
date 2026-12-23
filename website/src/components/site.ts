import data from "../data/releases.json";

const github = "https://github.com/coolbirdzik/CB-File-Hub";

// Architecture-specific macOS DMGs need a choice, like distro-specific Linux
// packages. Keep a direct link while the latest release has one legacy DMG.
// Windows gets the same treatment with the MSI installer, next to the Microsoft Store listing.
// The snapshot is refreshed on every release build, so these track the latest version.
const assets = data.releases.flatMap((r) => r.assets);
const latestMacAssets = data.releases.find((r) => r.assets.some((a) => a.platform === "macos"))
  ?.assets.filter((a) => a.platform === "macos") ?? [];
const latestDmg = latestMacAssets[0];
const latestMsi = assets.find((a) => a.platform === "windows" && a.ext === "msi");
// Older releases have no Quest APK; the button stays hidden until one does.
const latestQuestApk = assets.find((a) => a.platform === "quest");
// Linux packages have different FFmpeg ABIs. Let users choose their distro on
// the releases page instead of sending everyone the Debian 12 package.
const hasLinuxPackage = assets.some((a) => a.platform === "linux" && a.ext === "deb");

export const links = {
  microsoftStore: "https://apps.microsoft.com/detail/9nchpzkc4m5c",
  googlePlay: "https://play.google.com/store/apps/details?id=com.cbv.filehub",
  windows: latestMsi?.url ?? `${github}/releases/latest`,
  macos: latestMacAssets.length > 1 ? "/releases/" : latestDmg?.url ?? `${github}/releases/latest`,
  linux: hasLinuxPackage ? "/releases/" : undefined,
  quest: latestQuestApk?.url,
  privacy: "/privacy",
  terms: "/terms",
  releases: "/releases/",
  github,
};

// Anchor ids are kept from the previous static site so existing deep links still work.
// Rooted at "/" so the same links work from /releases and the 404 page.
export const nav = [
  { href: "/#local-subtitles", en: "AI subtitles", vi: "Phụ đề AI" },
  { href: "/#experience", en: "Experience", vi: "Trải nghiệm" },
  { href: "/#features", en: "Features", vi: "Tính năng" },
  { href: "/#platforms", en: "Platforms", vi: "Nền tảng" },
  { href: "/releases/", en: "Release notes", vi: "Bản phát hành" },
];

export const download = { en: "Download", vi: "Tải ứng dụng" };
