// jp.fei-yen.chromeoslike: 画面下のシェルフ
//
// ※ ライト版(jp.fei-yen.chromeoslike)と同じ内容。変えるときは両方そろえる
//
//   [ランチャー] ……… [Chrome][Parsec](中央寄せ)……… [トレイ][時刻/日付]
//
// 2026-12-06 に VM(Plasma 6.8.4)で GUI 調整したものを
// scripts/theme-dev.sh export で書き出し、その値をここに反映した。
// 書き出し(dumpCurrentLayoutJS)をそのまま使わないのは、
// 画面サイズごとの配置情報やダイアログの大きさなど、環境依存の値が混ざるため。

// --- デスクトップ: 壁紙は単色(ChromeOS 純正・ChromeOS-kde の壁紙は使わない) ---
desktops().forEach(function (d) {
    d.wallpaperPlugin = "org.kde.color";
    d.currentConfigGroup = ["Wallpaper", "org.kde.color", "General"];
    d.writeConfig("Color", "243,241,228");
});

// --- パネル ---
var panel = new Panel;
panel.location = "bottom";
panel.height = Math.round(gridUnit * 2.5);
panel.lengthMode = "fill";      // 画面の端から端まで
panel.floating = false;         // ChromeOS のシェルフは浮いていない
panel.hiding = "none";

// 左端: ランチャー(Kickoff)。アイコンは Google のロゴを使わない
var launcher = panel.addWidget("org.kde.plasma.kickoff");
launcher.currentConfigGroup = ["Shortcuts"];
launcher.writeConfig("global", "Alt+F1");
launcher.currentConfigGroup = ["General"];
launcher.writeConfig("paneSwap", true);    // カテゴリ一覧を右側に
launcher.writeConfig("systemFavorites", ["suspend", "hibernate", "reboot", "shutdown"]);

// 中央: タスクマネージャー(アイコンのみ)を左右のスペーサーで挟んで中央寄せ
panel.addWidget("org.kde.plasma.panelspacer");

var tasks = panel.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:com.google.Chrome.desktop",
    "applications:com.parsecgaming.parsec.desktop"
]);
tasks.writeConfig("fill", false);   // 空き領域を全部使わない(中央寄せのため)

panel.addWidget("org.kde.plasma.panelspacer");

// 右端: システムトレイと時計(時刻の下に「12月6日」、文字は小さめに固定)
panel.addWidget("org.kde.plasma.systemtray");

var clock = panel.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("showDate", true);
clock.writeConfig("dateDisplayFormat", "BelowTime");
clock.writeConfig("dateFormat", "custom");
clock.writeConfig("customDateFormat", "M月d日");
clock.writeConfig("use24hFormat", 2);           // 2 = 常に24時間表示
clock.writeConfig("autoFontAndSize", false);    // パネルの高さに合わせて文字を大きくしない
clock.writeConfig("fontFamily", "Noto Sans");
clock.writeConfig("fontSize", 11);
clock.writeConfig("fontWeight", 400);
clock.writeConfig("fontStyleName", "Regular");
