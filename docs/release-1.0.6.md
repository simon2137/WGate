# WGate 1.0.6 新版本特性

## 简体中文

1. 更新 1×2 的流量桌面卡片：第一行显示连接状态，第二行直接显示上下行流量。
2. 修正 桌面端（PC / 2 in 1）的后台保活：以前只在应用「退到后台」时才申请长时任务，而桌面端关闭窗口进托盘并不触发这个回调，现在只要隧道已连接或正在重连，长时任务在连接时就已持有，窗口收起、最小化、窗口状态变化时都会再确认一次，隧道断开后立即归还；同时应用与隧道扩展进程会按固定间隔各写一行存活记录，下次若再出现静默中断，日志里能直接分清是「进程被冻结」还是「扩展被回收」。
3. 修了 IPv6 隧道的两个小问题：复制出来的配置里 IPv6 端点以前漏了方括号，粘回去会解析成错误的主机名；只写地址、不写前缀时（如 Address = fd00::2）以前按 /32 下发，现在按 IPv6 的 /128。
4. 界面交互补了两处：隧道列表里每行的开关前多了一个向右的箭头，表示点这一行可以进入隧道详情（以前开关是这行唯一看得见的操作，详情不容易被发现）；列表和各设置页滑动到顶部或底部时会有回弹反馈。
5. 新增「合规使用提示」页面（支持 → 法律信息）：说明本应用只是客户端工具，本身不提供服务器、节点或网络通道，隧道两端由用户自行配置；并列出可用场景（自有或有权管理的网络、家庭 NAS、单位内网、已获审批的跨境与专线接入）、禁止行为与责任承担。
6. 修正 底部悬浮胶囊导航条上方的留白：设置、自动隧道、支持三个页面的列表底部间距原本是固定值，在手势条更高的机型上胶囊会压住最后一行，现在改为随安全区自适应。
7. 修正 隧道列表里的运行时长：以前这个计时只在页面恰好被重绘时才走，切到别的页面再回来会重新从 0s 算起；现在改为以连接实际建立的时刻为准，来回切换页面或点选其它隧道都不会再归零。

使用过程中有任何问题或建议，欢迎给作者发邮件（273156878@qq.com），感谢支持。

## 繁體中文

1. 更新 1×2 的流量桌面卡片：第一行顯示連線狀態，第二行直接顯示上下行流量。
2. 修正 桌面端（PC / 2 in 1）的背景保活：以前只在應用程式「退到背景」時才申請長時任務，而桌面端關閉視窗進托盤並不會觸發這個回呼，現在只要隧道已連線或正在重連，長時任務在連線時就已持有，視窗收起、最小化、視窗狀態變化時都會再確認一次，隧道中斷後立即歸還；同時應用程式與隧道擴充程序會按固定間隔各寫一行存活記錄，下次若再出現靜默中斷，紀錄裡能直接分辨是「程序被凍結」還是「擴充被回收」。
3. 修了 IPv6 隧道的兩個小問題：複製出來的設定裡 IPv6 端點以前少了方括號，貼回去會解析成錯誤的主機名稱；只寫位址、不寫前綴時（如 Address = fd00::2）以前以 /32 下發，現在以 IPv6 的 /128。
4. 介面互動補了兩處：隧道清單裡每一行的開關前多了一個向右的箭頭，表示點這一行可以進入隧道詳情（先前開關是這行唯一看得見的操作，詳情不容易被發現）；清單與各設定頁滑動到頂部或底部時會有回彈回饋。
5. 新增「合規使用提示」頁面（支援 → 法律資訊）：說明本應用程式只是用戶端工具，本身不提供伺服器、節點或網路通道，通道兩端由使用者自行設定；並列出可用情境（自有或有權管理的網路、家用 NAS、單位內網、已獲核准的跨境與專線連線）、禁止行為與責任承擔。
6. 修正 底部懸浮膠囊導覽列上方的留白：設定、自動隧道、支援三個頁面的清單底部間距原本是固定值，在手勢列較高的機型上膠囊會壓住最後一行，現在改為隨安全區自動調整。
7. 修正 隧道清單裡的執行時間：以前這個計時只在頁面恰好被重繪時才走，切到別的頁面再回來會重新從 0s 算起；現在改為以連線實際建立的時刻為準，來回切換頁面或點選其它隧道都不會再歸零。

使用過程中有任何問題或建議，歡迎寄信給作者（273156878@qq.com），感謝支持。

## English

1. The 1x2 card shows the state on line one, the traffic on line two.
2. Desktop (PC / 2-in-1) keep-alive: the task was asked for only on going to background, which a tray close never does. It is now held from connect and returned when the tunnel stops. Both processes log a liveness line, so a silent drop reads as frozen or reclaimed.
3. IPv6: a copied configuration keeps the endpoint's brackets, so the port no longer folds into the host; an address with no prefix (fd00::2) gets /128.
4. A chevron before each switch says the row opens that tunnel; lists spring back at either end.
5. New Responsible use page under Legal information: where the app may be used, where it may not, and who bears the liability.
6. Fixed the gap under the floating bar, which a taller gesture bar let cover a list's last row.
7. Tunnel uptime now counts from the connection, so it no longer resets to 0s after switching pages.

Questions? Email the author (273156878@qq.com). Thanks for using WGate!

> 英文件 984 字符（含换行），在 AGC 的 1000 字符上限内；三语条目一一对应，编号与顺序保持一致。
