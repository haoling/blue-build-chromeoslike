// jp.fei-yen.chromeoslike: 画面下のシェルフ(叩き台)
//
// 今使っている ChromeOS Flex の画面に合わせた配置:
//   [ランチャー] ……… [Chrome][Parsec](中央寄せ)……… [トレイ][日付・時計]
//
// 段階1で VM の中で GUI から調整したあと、scripts/theme-dev.sh export の
// 書き出し結果をもとにこのファイルを更新する。
// 設定キーは Plasma 6 のソース(plasma-desktop / plasma-workspace の main.xml、
// shell/scripting/panel.h)で確認したもの。Fedora 45 の Plasma 6.8 で
// 全部効くかは VM で要確認。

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
launcher.writeConfig("applicationsDisplay", 0);   // 0 = グリッド表示
launcher.writeConfig("favoritesDisplay", 0);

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

// 右端: システムトレイと時計(日付は時刻の横に「12月6日」形式)
panel.addWidget("org.kde.plasma.systemtray");

var clock = panel.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("showDate", true);
clock.writeConfig("dateDisplayFormat", 1);      // 1 = BesideTime
clock.writeConfig("dateFormat", "custom");
clock.writeConfig("customDateFormat", "M月d日");
