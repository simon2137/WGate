# WGate 1.0.6 新版本特性

## 简体中文

1. 新增一张 **1×2 的流量桌面卡片**（卡片列表里与其他卡片同名「隧道状态」）：第一行显示连接状态，第二行直接显示上下行流量（`↓ 1.2M ↑ 340K`，随流量每 2 秒刷新），右侧仍是连接/断开开关，不用打开应用就能看到隧道有没有在走数据。
2. 修正 **桌面端（PC / 2 in 1）的后台保活**：以前只在应用「退到后台」时才申请长时任务，而桌面端关闭窗口进托盘并不触发这个回调，进程一被冻结，隧道被系统回收后就没人把它拉回来，卡片还停在「已连接」。现在只要隧道已连接或正在重连，长时任务在连接时就已持有，窗口收起、最小化、窗口状态变化时都会再确认一次，隧道断开后立即归还；同时应用与隧道扩展进程会按固定间隔各写一行存活记录，下次若再出现静默中断，日志里能直接分清是「进程被冻结」还是「扩展被回收」。

流量数字是累计值：10 以下保留一位小数（`1.2M`），10 以上取整（`340K`），单位进位到 K / M / G；只有隧道连接时出现，断开或正在连接时回落为状态词，与 2×2 / 2×4 卡片的规则相同。

3. 支持 **IPv6 隧道**：地址、DNS、AllowedIPs、端点都可以是 IPv6（端点写成 `[2001:db8::1]:51820`）。顺带修了两个小问题：复制出来的配置里 IPv6 端点以前漏了方括号，粘回去会解析成错误的主机名；只写地址、不写前缀时（如 `Address = fd00::2`）以前按 /32 下发，现在按 IPv6 的 /128。

使用过程中有任何问题或建议，欢迎给作者发邮件（273156878@qq.com），感谢支持。

## 繁體中文

1. 新增一張 **1×2 的流量桌面卡片**（卡片清單裡與其他卡片同名「隧道狀態」）：第一行顯示連線狀態，第二行直接顯示上下行流量（`↓ 1.2M ↑ 340K`，隨流量每 2 秒更新），右側仍是連線/中斷開關，不用開啟應用程式就能看到隧道有沒有在傳資料。
2. 修正 **桌面端（PC / 2 in 1）的背景保活**：以前只在應用程式「退到背景」時才申請長時任務，而桌面端關閉視窗進托盤並不會觸發這個回呼，程序一旦被凍結，隧道被系統回收後就沒有人把它拉回來，卡片還停在「已連線」。現在只要隧道已連線或正在重連，長時任務在連線時就已持有，視窗收起、最小化、視窗狀態變化時都會再確認一次，隧道中斷後立即歸還；同時應用程式與隧道擴充程序會按固定間隔各寫一行存活記錄，下次若再出現靜默中斷，紀錄裡能直接分辨是「程序被凍結」還是「擴充被回收」。

流量數字是累計值：10 以下保留一位小數（`1.2M`），10 以上取整（`340K`），單位進位到 K / M / G；只有隧道連線時出現，中斷或正在連線時回落為狀態詞，與 2×2 / 2×4 卡片的規則相同。

3. 支援 **IPv6 隧道**：位址、DNS、AllowedIPs、端點都可以是 IPv6（端點寫成 `[2001:db8::1]:51820`）。順帶修了兩個小問題：複製出來的設定裡 IPv6 端點以前少了方括號，貼回去會解析成錯誤的主機名稱；只寫位址、不寫前綴時（如 `Address = fd00::2`）以前以 /32 下發，現在以 IPv6 的 /128。

使用過程中有任何問題或建議，歡迎寄信給作者（273156878@qq.com），感謝支持。

## English

1. A new **1x2 traffic desktop card** (listed under the same name as the others): the first line is the connection state, the second the down and up counters (`↓ 1.2M ↑ 340K`, live every two seconds), with the connect switch still on the right — the tunnel's traffic without opening the app.
2. **Background keep-alive fixed on desktop (PC / 2-in-1)**: the long-running task used to be requested only when the app went to the background, which a close-to-tray never does — once the process was frozen, a tunnel the system reclaimed stayed dead and the card still said "Connected". While a tunnel is up or reconnecting the task is now held from the moment it connects, re-asserted when the window is put aside, minimised or changes state, and given back as soon as the tunnel stops. Both the app and the tunnel extension also write a liveness line at a fixed interval, so a silent drop is now readable in the log as "the process was frozen" or "the extension was reclaimed".

The counters are cumulative: one decimal below ten (`1.2M`), a whole number above it (`340K`), carried up to K / M / G. They appear only while the tunnel is up and fall back to the state word when it is down or still connecting, exactly as the 2x2 and 2x4 cards do.

3. **IPv6 tunnels** are supported end to end: the address, DNS, allowed IPs and endpoint can all be IPv6 (write the endpoint as `[2001:db8::1]:51820`). Two small fixes came with it: an IPv6 endpoint used to be copied out without its brackets, which then parsed back as the wrong host name; and an address written without a prefix (`Address = fd00::2`) used to go to the tun as `/32` instead of IPv6's `/128`.

Questions or suggestions? Email the author (273156878@qq.com). Thanks for using WGate!
