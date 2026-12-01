# WGate 1.0.5 新版本特性

## 简体中文

1. 修正 2×2 桌面卡片的上下行流量不刷新：卡片上的 ↓ / ↑ 数字在连接期间会随流量变化（此前 2×2 卡片只在第一次显示时取一次数值，之后不再更新；2×4 卡片一直正常）。
2. 应用图标为分层资源（前景标记 + 背景底板），底板方角、整层不透明，桌面显示的圆角由系统统一遮罩生成；商店上传素材为方角、不透明的 1024×1024。
3. 桌面卡片实时显示上下行流量与已连接时长（每 2 秒刷新）；从多任务里清理应用或断开后，卡片立即变为「已断开」，不再停在「正在连接」；握手失败正在重试时卡片显示「正在连接」，与应用内状态一致。

使用过程中有任何问题或建议，欢迎给作者发邮件（273156878@qq.com），感谢支持。

## 繁體中文

1. 修正 2×2 桌面卡片的上下行流量不更新：卡片上的 ↓ / ↑ 數字在連線期間會隨流量變化（先前 2×2 卡片只在第一次顯示時取一次數值，之後不再更新；2×4 卡片一直正常）。
2. 應用程式圖示為分層資源（前景標記 + 背景底板），底板方角、整層不透明，桌面顯示的圓角由系統統一遮罩生成；商店上傳素材為方角、不透明的 1024×1024。
3. 桌面卡片即時顯示上下行流量與已連線時長（每 2 秒更新）；從多工清單清除應用程式或中斷連線後，卡片立即變為「已斷開」，不再停在「正在連線」；握手失敗正在重試時卡片顯示「正在連線」，與應用程式內狀態一致。

使用過程中有任何問題或建議，歡迎寄信給作者（273156878@qq.com），感謝支持。

## English

1. Fixed the 2×2 desktop card not refreshing its traffic: the ↓ / ↑ numbers now follow the tunnel while it runs (the 2×2 card used to take the values once, at its first paint, and never again; the 2×4 card was always fine).
2. The app icon is a layered resource (mark over a plate) with square corners and no transparent pixel, and the launcher's rounding is the system's mask; the store artwork is the same 1024×1024 square, fully opaque image.
3. The desktop card shows the traffic and the connected time live (every two seconds), turns to "Disconnected" at once when the app is cleared from the recents list or the tunnel stops, and says "Connecting…" while a handshake is being retried, the same word the app uses.

Questions or suggestions? Email the author (273156878@qq.com). Thanks for using WGate!
