# WGate 1.0.6 新版本特性

## 简体中文

1. 新增一张 **1×2 的「流量」桌面卡片**：第一行显示连接状态，第二行直接显示上下行流量（`↓ 1.2M ↑ 340K`，随流量每 2 秒刷新），右侧仍是连接/断开开关，不用打开应用就能看到隧道有没有在走数据。
2. 原来的 **1×2「隧道状态」卡片保留不变**：卡片列表里现在有两张 WGate 卡片——「隧道状态」（1×2 / 2×2 / 2×4）与「流量」（1×2），添加哪一张、放几张都互不影响，已有的卡片不会被替换或改版。
3. 本版只增加这一张卡片，其余功能、权限、图标与 1.0.5 一致。

流量数字是累计值：10 以下保留一位小数（`1.2M`），10 以上取整（`340K`），单位进位到 K / M / G；只有隧道连接时出现，断开或正在连接时回落为状态词，与 2×2 / 2×4 卡片的规则相同。

使用过程中有任何问题或建议，欢迎给作者发邮件（273156878@qq.com），感谢支持。

## 繁體中文

1. 新增一張 **1×2 的「流量」桌面卡片**：第一行顯示連線狀態，第二行直接顯示上下行流量（`↓ 1.2M ↑ 340K`，隨流量每 2 秒更新），右側仍是連線/中斷開關，不用開啟應用程式就能看到隧道有沒有在傳資料。
2. 原本的 **1×2「隧道狀態」卡片保留不變**：卡片清單裡現在有兩張 WGate 卡片——「隧道狀態」（1×2 / 2×2 / 2×4）與「流量」（1×2），新增哪一張、放幾張都互不影響，既有的卡片不會被替換或改版。
3. 本版只增加這一張卡片，其餘功能、權限、圖示與 1.0.5 一致。

流量數字是累計值：10 以下保留一位小數（`1.2M`），10 以上取整（`340K`），單位進位到 K / M / G；只有隧道連線時出現，中斷或正在連線時回落為狀態詞，與 2×2 / 2×4 卡片的規則相同。

使用過程中有任何問題或建議，歡迎寄信給作者（273156878@qq.com），感謝支持。

## English

1. A new **1x2 "Traffic" desktop card**: the first line is the connection state, the second the down and up counters (`↓ 1.2M ↑ 340K`, live every two seconds), with the connect switch still on the right — the tunnel's traffic without opening the app.
2. The original **1x2 "Tunnel status" card is unchanged**: the picker now lists two WGate cards, "Tunnel status" (1x2 / 2x2 / 2x4) and "Traffic" (1x2). Placing one, or several, leaves the other alone; a card already on the desktop is never replaced or restyled.
3. This release adds that one card; everything else — features, permissions, icon — is the same as 1.0.5.

The counters are cumulative: one decimal below ten (`1.2M`), a whole number above it (`340K`), carried up to K / M / G. They appear only while the tunnel is up and fall back to the state word when it is down or still connecting, exactly as the 2x2 and 2x4 cards do.

Questions or suggestions? Email the author (273156878@qq.com). Thanks for using WGate!
