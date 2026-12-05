# WGate 1.0.6 新版本特性

## 简体中文

1. 新增一张 1×2 的流量桌面卡片（卡片列表里与其他卡片同名「隧道状态」）：第一行显示连接状态，第二行直接显示上下行流量（↓ 1.2M ↑ 340K，随流量每 2 秒刷新），右侧仍是连接/断开开关，不用打开应用就能看到隧道有没有在走数据。
2. 修正 桌面端（PC / 2 in 1）的后台保活：以前只在应用「退到后台」时才申请长时任务，而桌面端关闭窗口进托盘并不触发这个回调，进程一被冻结，隧道被系统回收后就没人把它拉回来，卡片还停在「已连接」。现在只要隧道已连接或正在重连，长时任务在连接时就已持有，窗口收起、最小化、窗口状态变化时都会再确认一次，隧道断开后立即归还；同时应用与隧道扩展进程会按固定间隔各写一行存活记录，下次若再出现静默中断，日志里能直接分清是「进程被冻结」还是「扩展被回收」。
3. 修了 IPv6 隧道的两个小问题：复制出来的配置里 IPv6 端点以前漏了方括号，粘回去会解析成错误的主机名；只写地址、不写前缀时（如 Address = fd00::2）以前按 /32 下发，现在按 IPv6 的 /128。

使用过程中有任何问题或建议，欢迎给作者发邮件（273156878@qq.com），感谢支持。

## 繁體中文

1. 新增一張 1×2 的流量桌面卡片（卡片清單裡與其他卡片同名「隧道狀態」）：第一行顯示連線狀態，第二行直接顯示上下行流量（↓ 1.2M ↑ 340K，隨流量每 2 秒更新），右側仍是連線/中斷開關，不用開啟應用程式就能看到隧道有沒有在傳資料。
2. 修正 桌面端（PC / 2 in 1）的背景保活：以前只在應用程式「退到背景」時才申請長時任務，而桌面端關閉視窗進托盤並不會觸發這個回呼，程序一旦被凍結，隧道被系統回收後就沒有人把它拉回來，卡片還停在「已連線」。現在只要隧道已連線或正在重連，長時任務在連線時就已持有，視窗收起、最小化、視窗狀態變化時都會再確認一次，隧道中斷後立即歸還；同時應用程式與隧道擴充程序會按固定間隔各寫一行存活記錄，下次若再出現靜默中斷，紀錄裡能直接分辨是「程序被凍結」還是「擴充被回收」。
3. 修了 IPv6 隧道的兩個小問題：複製出來的設定裡 IPv6 端點以前少了方括號，貼回去會解析成錯誤的主機名稱；只寫位址、不寫前綴時（如 Address = fd00::2）以前以 /32 下發，現在以 IPv6 的 /128。

使用過程中有任何問題或建議，歡迎寄信給作者（273156878@qq.com），感謝支持。

## English

1. A new 1x2 traffic card (same name as the other cards): the state word on top, the down and up counters (↓ 1.2M ↑ 340K) below, refreshed every two seconds, with the switch on the right.
2. Fixed the desktop (PC / 2-in-1) keep-alive: the long-running task was requested only when the app went to the background, which a close-to-tray never does, so a reclaimed tunnel stayed dead behind a card that still said "Connected". It is now held from connect, re-asserted when the window is put aside, and given back when the tunnel stops; both processes also write a liveness line at a fixed interval, so a silent drop shows in the log.
3. Two small IPv6 fixes: a copied configuration keeps the endpoint's brackets, so pasting it back no longer folds the port into the host name; and an address written without a prefix (fd00::2) gets IPv6's /128 instead of /32.

Questions or suggestions? Email the author (273156878@qq.com). Thanks for using WGate!
