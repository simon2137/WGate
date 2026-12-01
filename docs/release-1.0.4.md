# WGate 1.0.4 新版本特性

## 简体中文

1. 修正应用图标：改为分层图标（前景标记 + 背景底板），底板方角、整层不透明，不再自带圆角与透明像素；商店上传图同为方角、不透明的 1024×1024。
2. 桌面卡片实时显示上下行流量：隧道连接期间卡片上的 ↓ / ↑ 与已连接时长每 2 秒刷新一次，不再停在建连那一刻的数值。
3. 修正卡片状态：从多任务里清理应用（或断开隧道）后，卡片立即变为「已断开」，不再一直停在「正在连接」；握手失败正在重试时，卡片显示「正在连接」，与应用内状态一致。
4. 修正卡片的刷新与自愈：连接中的卡片由后台持续推送；应用被系统强制结束后，最迟 5 分钟由桌面刷新把状态纠正为真实状态。

使用过程中有任何问题或建议，欢迎给作者发邮件（273156878@qq.com），感谢支持。

## 繁體中文

1. 修正應用程式圖示：改為分層圖示（前景標記 + 背景底板），底板方角、整層不透明，不再自帶圓角與透明像素；商店上傳圖同為方角、不透明的 1024×1024。
2. 桌面卡片即時顯示上下行流量：連線期間卡片上的 ↓ / ↑ 與已連線時長每 2 秒更新一次，不再停在建立連線那一刻的數值。
3. 修正卡片狀態：從多工清單清除應用程式（或中斷連線）後，卡片立即變為「已斷開」，不再一直停在「正在連線」；握手失敗正在重試時，卡片顯示「正在連線」，與應用程式內狀態一致。
4. 修正卡片的更新與自我修復：連線中的卡片由背景持續推送；應用程式被系統強制結束後，最遲 5 分鐘由桌面更新把狀態修正為實際狀態。

使用過程中有任何問題或建議，歡迎寄信給作者（273156878@qq.com），感謝支持。

## English

1. Fixed the app icon: it is a layered icon now (mark on top, plate below) with square corners and no transparent pixel anywhere, and the store artwork is the same 1024×1024 square, fully opaque image.
2. The desktop card shows the traffic live: while a tunnel runs, ↓ / ↑ and the connected time on the card refresh every two seconds instead of freezing at the moment the tunnel came up.
3. Fixed the card's state: clearing the app from the recents list (or disconnecting) now turns the card to "Disconnected" at once instead of leaving it on "Connecting…", and a tunnel that is retrying its handshake shows "Connecting…", the same word the app uses.
4. Fixed how the card is refreshed: a running tunnel is pushed from the background, and a card left behind by a force-killed app corrects itself on the launcher's next refresh, at most five minutes later.

Questions or suggestions? Email the author (273156878@qq.com). Thanks for using WGate!
