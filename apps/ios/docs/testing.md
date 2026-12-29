# 验证

## 自动化测试与 CI

单测使用固定输入、隔离存储和可控时间。UI 测试使用稳定的可访问性标识、条件等待
和独立的成绩文件。涉及视觉或设备交互的改动，在 PR 中记录验证方式和结果。

用 `testSyncedPaletteWaitsUntilLeavingTimer` 在模拟器隔离偏好中模拟 iCloud 写入，验证计时首页不变色，切换到设置时采用最新值，设置页立即响应新值，手动改色后返回计时页沿用新色。未切走就退出时，重启采用已同步的值。双设备验证时，在首页和多人 PK 计时期间从另一台设备修改配色及明暗偏好，检查离开计时页后生效。启动动画不等待同步。

用 `AppPaletteTests` 和 `SolveFlowTests/testAppColors` 检查六套预设主题、计时数字预览和重启后的主题保留。竖屏检查六枚圆形色卡在底部排成一行，只有选中项带对勾，触控区至少 44 × 44 pt，预览区的项目图标、打乱公式、读数和平均成绩随主题变化。横屏检查侧边导航不遮挡选项。切换明暗外观，确认文字、单色图标和设置选项随主题更新，次要文字清晰可读。经典蓝和黑白保留系统主文字色。用 `testPickerTintAfterChangingPalette` 在薰衣草紫下重启，依次选择经典蓝、薄荷绿、暖橙和黑白。返回设置时核对外观、语言、成绩产生方式和计时器时间显示的选项值与箭头。「界面配色」右侧色卡随选择和明暗模式更新，VoiceOver 可读出主题名。其他右侧文字选项值使用次要文字色，保留选择器的双箭头和跳转入口的单箭头。核对成绩序号、日期、未选中的平均选项和计时页最近成绩。用 `testPresetColorsKeepPressFeedback` 检查樱花粉和薄荷绿主题下的起停，确认按住和就绪时只改变读数颜色，数字位置不变。在浅色和深色下对照预览、普通计时和多人 PK，检查按下变红、就绪变绿，确认打乱图和统计图表配色不变。用薄荷绿和樱花粉对比待机、按住和就绪读数。切到暖橙主题，检查成绩确认面板的判罚选中前后、确认和删除按钮在明暗模式下是否清晰。

语言测试见 `AppLanguageTests` 和 `SolveFlowTests/testLanguageCanReturnToFollowingTheSystem`。在「设置 → 通用 → 语言」依次切换繁体中文、日语、韩语、简体中文，检查设置和成绩标签即时更新，再切回跟随系统并更改系统语言重启。检查三份翻译表的键和参数数量一致。

App 单测位于 `CubeginTests/`，通过正式工程的 `CubeginApp` scheme 执行。覆盖
计时输入和中断、打乱预取、成绩迁移和读写、分组和罚时，以及从 mo3 到 ao10000
的滚动统计。计时用例使用固定打乱、可控的单调时间和独立的临时存储。

DCTimer 导入测试用合成备份验证逐组切换项目。首次打开、重新预览和撤回后再打开时，有新增成绩的分组默认勾选，导入位置未选。有可导入成绩但未选位置时，点「导入」应保留「导入位置」标题，分组行短暂显示红色细边框，卡片下方显示红色小字「请选择导入位置」，点「分组」才展开系统下拉菜单。提示出现后「导入」置灰，选定位置后提示消失且「导入」恢复可用。分别选择两种位置，核对选择后仍停在预览，点「导入」后才写入。取消最后一个勾选后禁用导入。确认「本次不导入」默认收起，点这一行展开明细。勾选和取消勾选分组时，检查四项原因始终显示，零值显示为 0，分组位置不变。点「本次不导入」旁的信息按钮，检查浮层显示四项说明，关闭浮层后勾选和展开状态不变。再次点这一行收起明细，检查箭头切换时「可导入」和「本次不导入」两行保持原位。用三阶标记的金字塔分组切换至魔表再切回金字塔，核对零条时仍可改选、原始记录重新参与校验、重复成绩保持原项目。UI 测试另覆盖未匹配分组手动指定项目、勾选和撤回。切换到「训练」并选择 PLL 后，重新打开浮层应展开对应分类并勾选 PLL。单测验证导入后保留完整训练项目 ID，计时项目不变。

开启模拟同步后，重启 App、撤回并重新导入同一份备份，核对实际新增条数和撤回入口。单测覆盖同步中途关闭、撤回后重启、切换项目和分组、跨设备重新导入、离线编辑冲突以及手动删除保护。

`CubeginUITests/` 通过同一个 scheme 运行。当前 XCUITest 从冷启动开始，等待真实 SDK
生成三阶打乱，长按并松开开始计时，点按停止，标记 DNF，再重启 App 打开成绩详情并校验
罚时和原打乱。Debug App 根据测试会话 ID 使用独立的临时成绩文件，两次启动共用该文件。
用 `SolveFlowTests/testFormulaHintDescriptionsDoNotSelectMethods` 检查三阶求解列表和斜转单解法面板，验证面板首页和求解列表的说明浮层、点外部关闭、列表不移位及返回时保留原选择。核对浅色和深色下的说明按钮与文字，检查放大字体后说明完整换行。

用 `testPuzzleSettingsSection` 检查「魔方」分组位置以及「魔方配色」「辅助公式」两个入口的跳转。用 `PuzzleColorTests` 检查六类项目的真实 SDK 打乱图、颜色交换、项目归属和隔离存储中的同步。用 `testPuzzleColors` 验证预设、网格、光谱和 RGB 输入之间的切换，以及六类魔方的长按拖动交换、取消、保存和重置。八面体按打乱图方向排列，左组从上顺时针为 U、R、F、L，右组为 B、BL、D、BR。确认 BR 面能选择默认灰色且无法选择 L 面用的紫色。长按时色块浮起，拖到其他面时目标面略微缩小并显示柔和投影，过程中不应出现黑白内框或系统复制加号。原地松手或拖至空白处松手时，配色应保持不变，也不应打开选色器。编辑 U 面时，确认预设和网格里的黄色均已禁用，白色可选。自定义输入纯红色时，确认选色器提示 R 面已使用且无法完成。改为与 L 面接近的橙色，确认提示更新且允许保存。恢复默认后提示应消失。真机验收时，在同一 iCloud 账号的两台设备开启同步，分别修改不同类型的颜色，确认双方收到更新且互不覆盖。再关闭一台的同步，另一台恢复默认，检查关闭同步的设备保持本地颜色，重新开启后采用云端颜色。
辅助公式用例切换 Cross 和 XCross，核对转体在公式开头，直接拖动两条解法，并验证重新打开时恢复上次方法和顺序。单测验证不同项目、分组和方法的偏好隔离，以及新打乱按保存的目标顺序显示。训练界面用例通过项目弹窗的分段按钮选择训练项目，检查简单 XCross 显示入口、PLL 隐藏入口。使用 SDK 验证简单十字与简单 XCross 只返回 D 面，以及 F2L 训练省略已完成的 Cross。
横屏用例另外检查双栏内容、右侧四个 Tab 的切换、开表时隐藏侧栏且数字横纵居中、停表后回到右栏、
从左侧和原侧栏区域点按停表、转屏时保留成绩详情，以及项目列表滚回顶部后可选择三阶速拧。
`testToolsNavigation` 从底栏进入「工具 → 多人 PK」，核对默认平均制和 5 轮，先选二阶速拧，再选 4 人、胜场制和 3 轮，点击「开始 PK」检查中间打乱区上下等分的四人布局、独立计时和左边缘右滑退出，返回后再次进入核对人数，再返回首页核对打乱未变，再从横屏侧栏打开工具页，检查卡片避开侧栏。单个工具高 110pt，在 iPhone 上占满内容区宽度，竖屏左右各留 24pt。iPhone 首行距顶部安全区 24pt，多张卡片宽高比为 3:2，每张最大宽度 280pt。工具网格单测覆盖窄窗换行、宽屏四列和五列，以及工具数量少于可用列数时的宽度上限。

`testMatchPreferencesAfterRelaunch` 在同一个隔离会话内开始二阶三人单轮 PK，重启 App 后核对设置，切到三阶检查默认值，再切回二阶确认未开局的修改没有覆盖记录。`matchPreferencesRememberOnlyStartedEvents` 另检查无限轮、胜场制、不同项目独立保存及不支持项目的回退。

`MatchTimerTests` 用可控时间点覆盖四人同时或先后开表、停表的组合、取消按住与时间上限。`testMatchTwoAndThreePlayers` 检查双人上下对坐、三人上单下双的分区范围、同时开表、独立停表和加罚。对照截图确认同一局各分区的基础字号一致。`testMatchConcurrentTouches` 在模拟器用双指手势和两次单指触摸检查四区互不干扰，确认所有人停表后才标出本轮最快，并检查待机、部分开表、全员计时、部分停表和全员停表时中间均显示同一条打乱。检查首次同时停表时只有对应分区撒花，彩纸不越过分隔线，后续停表和加罚不重复触发。对照待机、计时、部分完成和全部完成的截图，检查零延迟待机时隐藏「开始计时」，旁白仍提供该提示，并核对分隔线和渐变背景。停表后「+2」和「DNF」按钮取代「完成」文字，检查加罚和撤销不影响仍在计时的玩家，全部完成后皇冠随成绩更新。`testMatchLongestTime` 在隔离测试会话中注入上限读数，检查横竖屏四区的 9:59:59.999 和加罚后的 10:00:01.999+ 并保留截图。对照截图确认上排两块朝向屏幕对侧，下排正向，玩家位置不变。

`testMatchHistory` 在隔离的测试目录中验证设置页的历史入口、空状态、四人对局结算、重启后读取、分享入口、只读详情、左滑取消删除、确认删除及重启后的空列表。用同一 iCloud 账号的两台设备验证开启同步后旧对局和新对局都能出现，断网删除一场后联网，另一台设备应移除对应记录，个人成绩不受影响。`matchHistoryRoundTrip` 验证打乱和罚时往返、时间倒序、重复写入、不保存昵称、排除未完成轮次及损坏文件隔离。

`testMatchScoringInfo` 验证赛制说明可同时查看两种规则，关闭浮窗后保留原选择，并可正常切换赛制。

`testMatchNicknames` 核对昵称入口、编辑页、已命名人数和临时昵称在计时、罚时旁白和总排名中的显示，关闭战报、切换项目后恢复默认名称。`ToolGridTests` 检查中英文混排、空白回退和偏好设置不保存昵称。

`testMatchRoundTransition` 核对停表后仍显示 1/5，换轮后双方同步显示 2/5。`testMatchUnlimitedRounds` 核对四人七阶无限轮的轮次、皇冠和最长用时布局。对照三人七阶最后一轮截图，检查皇冠位于末位数字右上角，底部提示避开摄像头和罚时按钮。

`testFourPlayerReport` 在模拟器的隔离测试会话中用 `CUBEGIN_UI_TEST_MATCH_REPORT=1` 注入含 +2 和 DNF 的五轮四人样例，检查总排名顺序、按玩家编号固定的每轮成绩、分享入口，以及再来一局后打乱更新、轮次回到 1/5 和四人归零。`testFourPlayerTiedReport` 检查四人最长成绩并列和关闭战报。核对手机和平板的截图及减弱动态效果，确认顶部色块避开导航标题、并列冠军各自显示皇冠，装饰不改变表格位置。对照练习统计分享图核对 PK 分享图的项目图标、标题和卡片间距。对照结算页核对首轮、末轮和罚时。检查分享图中的昵称均替换为玩家编号，底部日期时间和 Cubegin 标志应分行居中。长局检查第 50 轮、下一张第 51 轮和页码。

`testMatchEarlyExit` 在正在计时的玩家区域从左边缘右滑，检查计时不中断且不弹窗。首轮全员停表后右滑，检查取消后成绩、DNF 和打乱不变，再次右滑并确认提前结算，核对排名和返回设置页。

`testMatchRoundTransition` 检查提前停表时不出现换轮提示，全员完成后提示可见，DNF 和 +2 的点击区相邻且各自至少为 44 × 44pt，两项互斥且可撤销，轻点换轮更新打乱且所有计时器归零。`testMatchFinalResults` 检查三人七阶的最后一轮、DNF 用时、成绩页与结束对局。单测覆盖换轮冷却、旧触点仍在屏幕上、全员 DNF、两种赛制的排名与并列、未完成轮次排除，以及 4、5、20、21、50、100 和 1000 轮的 DNF 裁剪边界。

`matchExcludesBlindfoldedAndMultiPuzzleEvents` 检查同屏 PK 的 13 个非盲拧单魔方项目及打乱和图形生成，确认普通计时仍保留三盲、四盲、五盲和多盲。`testTwoPlayerMatchScrambles`、`testThreePlayerMatchScrambles` 和 `testMatchScrambles` 分别在双人、三人和四人局检查三阶、七阶和五魔方的打乱区高度。三人局检查上下两排按 40% 和 60% 分配打乱区以外的高度，双人和四人局仍平分。图文完整时核对展开入口隐藏。双图布局的两张状态图应在屏幕右侧同列、朝向相反。按上图、下图、上图、下图的顺序切换，检查只放大上侧、两侧同时放大、只放大下侧及恢复图文四种状态。每侧放大时只隐藏本侧公式，状态图按原朝向在该侧居中，另一侧和计时区边界不变。其余情况检查点击展开、双侧公式一致性、两张状态图渲染成功及关闭后所有计时器仍为零。对比 iPhone、Duo 内屏与 iPad 的收起态截图，确认各人数对局在常规 iPhone 和宽窗口上均能显示上下相向的三阶打乱和两张图，常规 iPhone 的七阶和五魔方应在两份公式右侧各显示一张横向状态图，屏宽至少 375pt 时每张图都应宽于 130pt，打乱区不超过屏高的 50%。iPad 窗口宽度达到 600pt 时，五魔方打乱区不超过窗口高度的 35%，窗口高度达到 1100pt 时检查两侧图文同时显示。其余情况上限为屏高四分之一。iPhone 另检查四人对局保持竖屏。

`testMatchDiagramRecovery` 在隔离会话里用 `CUBEGIN_UI_TEST_MATCH_STALLS` 让上侧打乱图连续超时一次或两次，检查自动恢复、原位手动重试、下侧放大状态、打乱和分区边界。用 `testMatchLongestTime` 核对小屏并列最快时，皇冠与屏幕边缘、中线均留有间距。

「多人 PK」旁显示「更多在路上」，点按占位卡片不会进入设置页。`testToolsGridPreview` 检查横竖屏的等宽、对齐、间距和高度。iPad 另检查内容区居中且最宽 760pt，首行位于顶部导航下方且没有页面标题，卡片最高 160pt。进入「多人 PK」设置页后检查主导航隐藏，顶部返回按钮可点，进入双人计时页后主导航仍隐藏，逐级返回卡片页后主导航恢复。
横屏成绩用例检查统计内容滚动时经过固定的分组和视图按钮，并验证概要下方的趋势、分布切换和筛选控件。旋转到灵动岛在右的一侧后，检查图表控件和单次成绩行均避开导航列。
左右横屏分别记录计时首页、单次成绩、平均成绩、统计和设置截图，比较页头与卡片的左右边界，并检查成绩行的触摸区域与侧栏分开。
竖屏记录首页、单次成绩和设置的边距，并检查成绩列表滚过固定的分组和视图按钮后，按钮仍可操作。
触屏和空格在按住期间保留计时首页布局和原读数。启动延迟为零时，按下立即变绿。启动延迟大于零时，按下变红，到时变绿。提前松手恢复原色，达到延迟后松手进入观察或计时。上滑取消在触屏就绪后即可触发。
在支持触感的真机上，开启「计时触感」，分别用零启动延迟和非零启动延迟长按，确认变绿后继续按住 150 毫秒时和停表时各触发一次重档触感。检查触感触发前松手、滑入取消区或启用 WCA 观察时无就绪触感。关闭设置后重复长按和停表，确认两处都无触感。
计时页统计在分组零把时隐藏。第一把后显示次数，有有效成绩时显示总平均和最好单次。窗口满后才显示对应滚动平均，结果为 DNF 的窗口也要显示。

成绩庆祝以当前项目的当前分组为准。保存首次有效成绩或严格打破已有单次、Ao5、Ao12 纪录时，先显示成绩，等待 0.2 秒后自动播放。同一条成绩命中多项纪录时合并展示一次，首次有效 Ao5 或 Ao12 和追平纪录均不触发。单测覆盖手动保存、分组隔离、判罚后部分纪录仍成立，以及恢复判罚后自动播放去重。

刷新纪录的有效成绩在最后一位数字右上角显示倾斜的金色皇冠。单次是实心皇冠，Ao5 和 Ao12 在皇冠内分别镂空 `5`、`12`。同一把刷新多项时，皇冠按单次、Ao5、Ao12 的顺序选一项，庆祝提示列出所有纪录。皇冠随读数缩放，按住、观察、开表或失去纪录后收起。首次成绩沿用首次庆祝提示。

符合条件的最新成绩在 +2、DNF 和删除之后显示礼花按钮。点按立即重播，在等候自动播放时点按也只播一次。改判罚后没有任何纪录时隐藏，改回来时恢复按钮。界面用例验证首次停表自动播放、改为 DNF、恢复后只允许手动重播，以及删除后入口消失。

彩纸从屏幕底部左右两角贴边喷出。每次庆祝在计时页底部居中显示一颗单行的系统玻璃胶囊。同一把刷新多项时按单次、Ao5、Ao12 排列在同一条提示中，提示淡入后再淡出。单次和首次成绩的庆祝动画应用在概要的 best 数值上，Ao5、Ao12 的动画应用在概要里对应的数字上。首次播放后，对应数字持续使用成绩列表的最佳成绩绿色，重播时保持绿色。更换最新成绩或判罚使某项纪录失效时，按当前成绩重新判断。普通 iPhone 竖屏的提示在底部导航上方预留 24 pt。Duo 半折竖屏时，提示浮在成绩概要和打乱图上方。概要和打乱图保留 8 pt 折痕边距，庆祝前后位置一致。彩纸从上半屏的底部两角喷出。动画期间仍可点按计时页控件。单测覆盖八种提示的中英文文案。UI 测试覆盖首次成绩、仅 Ao12、Ao5 与 Ao12 同时刷新，以及三项纪录合并成一条提示后的对齐和自动消失。开启系统「减少动态效果」后检查成绩保持静态。

用 `SolveFlowTests/testInlineFormulaHintsFollowScrambleAndEvent` 检查常规二阶、斜转、金字塔和 Square-1 的辅助公式位置、计时隐藏、停表更新和切回三阶后的清理。用 `SolveFlowTests/testHintPanelSettings` 检查从辅助面板的齿轮直接进入「随打乱显示」项目列表并保存后，返回仍显示原解法和结果。用 `SolveFlowTests/testInlineRouxBottom` 检查 Roux 底色单选、四行标签和横竖屏边界，Rust 测试 `roux_fixed_bottom_replays_four_left_blocks` 回放六种底色的第一块。用 `SolveFlowTests/testInlineEOBottom` 检查 EOLine 和 EOFC 的单选底色、切换解法和双行轴向标签，用 `inlineEOUsesTwoAxesPerBottom` 核对速拧和单手六种底色的求解目标与转体。用 `SolveFlowTests/testInlineAssistSettings` 检查关闭、方向全选与清空、完成按钮校验、复形解法、保存和首页显示。检查三阶三列和金字塔两列的方向按钮，长按拖动后保持原有选中状态。手动确认跨行排序后重新打开仍保留顺序，辅助面板切换方法不影响首页。对照 iPhone 横竖屏、Duo 半折竖屏和 iPad 最小窗口，确认单向时省略标签并保留起手转体，多向时恢复方向标签。检查三阶六向 Cross 和 XCross 每行一个方向，起手转体和各步清晰分开，空间充足时打乱与提示之间的空白增大，紧凑时自动缩小，计时数字位置保持不变。二阶、斜转和金字塔的多向解法分两列且各自单行，Square-1 长复形公式可以换行。

在 iPad 上将首页窗口缩到 375 × 700pt，检查待机读数使用 76pt 基准字号。用隔离成绩检查 9:59:59.999 和 9:59:59.999+，确认毫秒和加号均完整可见，停表按钮与打乱图无重叠。逐渐拉宽窗口，检查数字平滑放大。

计时显示需覆盖实时、到秒和仅观察。检查 WCA 观察读数和停表后的三位小数，并确认切到手动后轻点计时区直接打开录入。手动录入覆盖分格从左到右输入、高亮当前格、点选改单格、非零时可提前保存、分钟和秒位校验、小时位、+2、空时间 DNF、取消和保存失败重试。只有保存成功才推进打乱。成绩详情的无惩罚、+2 和 DNF 始终单选。零秒 DNF 在详情及计时页均不可修改判罚。iPhone 竖屏录入时对照键盘弹出前后的截图，确认底部面板贴着键盘，背后的计时页保持原位。检查小窗口和横屏键盘弹出后，判罚和保存操作仍可到达。

四向轻扫默认均为「无」，已保存的选项优先。界面用例从「设置 → 计时 → 手势」分别设置四向轻扫，重启后验证生成新打乱和单次手动录入。保存后仍可继续计时。删除快捷操作弹出确认框，确认后更新读数。选「无」时轻扫不执行操作。从按下到就绪后 150 毫秒这段时间内，总位移超过 10 pt 会开始追踪轻扫。松手时，主方向位移至少 44 pt，且大于另一轴位移的 1.5 倍，才会按轻扫处理。在计时区域内未达到轻扫条件时，松手按原启动延迟判断是否起表。检查两阈值之间的左右短拖动、长按后的横向和向下移动，以及计时前和观察期间的上滑取消。就绪后按住 150 毫秒再上滑到取消区，区内松手应取消起表。快速轻扫在此之前已达到阈值时，稍晚松手也应执行快捷动作。

新功能红点见 [接入说明](architecture.md#接入新功能)。在 Debug 构建用独立的 `CUBEGIN_UI_TEST_SESSION`（UUID）隔离提醒记录，设置 `CUBEGIN_UI_TEST_PREVIOUS_VERSION=1.0.0`、`CUBEGIN_UI_TEST_VERSION=1.3.0` 模拟跨版升级。省略前一版本并换新会话可模拟首次安装。检查「设置」与「成绩确认方式」同时显示红点。进入设置后保留，进入详情后消失，同会话重启不恢复。手动录入时隐藏。模拟器不连接 iCloud，跨设备验证使用同一账号的两台真机。

打开「设置 → 计时 → 成绩确认方式」，核对三张预览。自动保存、弹窗确认、纯净模式各占一行。每行左侧显示预览，中间显示名称，右侧显示选中标记。检查弹窗截图的语言与主题。点击整张卡片切换模式，返回设置检查摘要，再次进入核对选中项。选择「弹窗确认」。停表后检查触屏和空格均不能起表，点「确定」、+2 或 DNF 应各自一次保存并关闭。检查观察判罚。点「删除」应直接关闭弹窗并切换到下一条打乱，不再询问，已保存的成绩和统计保持不变。确认前统计不变，确认后计时页隐藏成绩操作和重播按钮，破纪录时仍自动庆祝。多盲停表只显示一次录入面板，保存后不显示删除和重播庆祝按钮。切回「自动保存」后验证下列操作。

用 `testMinimalTimerResultPanel` 检查纯净模式停表后无弹窗、无按钮，上滑打开成绩面板加罚，下滑确认删除后回显上一条成绩，再通过面板标记 DNF 和删除，删空后归零。

在打乱公式上测试四个方向的快捷手势，打乱图、成绩概要和计时数字处测试长按启动。停表后短点成绩操作执行按钮动作，长按至少 250 毫秒且满足就绪条件后，松手只进入计时或 WCA 观察。用删除按钮分别验证短点后出现确认框、长按后直接起表。成绩操作的点击区域高 44 pt。确认「项目」和「辅助公式」图标仍对齐原有内容边缘，并点按两者朝向页面中心的扩展区域。顶部按钮的点击区域至少为 64 × 44 pt。

打乱图回归覆盖后台进程退出、前台重建、旧 WebView 回调、同图的新打乱超时后仍能补图，以及切回计时页时恢复已渲染或已兜底的状态。
`testTimedSolveUsesTheCurrentScrambleWhenTheDiagramTimesOut` 模拟网页加载无响应，
确认超时后切出再切回计时页仍能从公式开始计时，并在成绩详情核对保存的是同一条打乱。

在 Device Hub 拖动 Duo 开合滑块并旋转设备，先确认内屏已点亮。运行 `testDuoFoldedPortrait` 系列及 `testDuoInnerRightStatusColumnTabsAreUsable` 后检查是否跳过。内屏横屏时 XCTest 可能仍报告竖屏窗口尺寸，`captureScreen` 会保存各屏截图。按画面核对方向和折痕位置，忽略熄屏的黑图。

Duo 半展开竖屏时，计时页根据系统报告的活动横向折痕启用上下布局。单测检查横向折痕的选择，以及完全展开、纵向折痕和超出页面的折痕。Duo 界面用例检查上半屏长打乱公式、成绩概要和打乱图的间距，以及下半屏观察和计时读数的位置。验证项目和辅助公式按钮的边缘可点，按钮间的空白不会开表。开表沿用读数的红绿反馈，验证上滑取消、停表和加两秒。
Duo 内屏展开横屏时，对照两个横屏方向，确认导航胶囊与右侧系统状态栏同列，首页、成绩、工具和设置都可点。界面用例关闭机型匹配，验证 App 仍能根据系统折痕区域识别内屏并使用对应布局。
待机布局还需检查三阶和五魔方，确认五魔方的七行打乱清晰可读，公式和待机读数有足够间距。
Duo 半展开竖屏时，上半屏内容在观察或计时期间保持模糊，停表后恢复清晰。
普通竖屏下，触屏与空格均在松手进入观察或计时后才将读数移到上半屏中央，并收起打乱图和成绩概要。上滑取消只用于触屏输入。
WCA 观察期间，按住或上滑取消时观察读数继续更新。
进入 WCA 观察和从观察开表都在松手时生效，无需等待设置的长按时长。普通计时仍按设置判断长按时长。
成绩、统计和设置共用顶部柔和滚动边缘。调整固定页头或滚动效果时，三页一起检查，覆盖 iPhone、iPad 和 Duo 的竖屏及横屏布局。确认内容从页头下方滚过、页头保持固定，Duo 外屏的侧栏区域也没有滚动条遮挡。
评分邀请需要至少 12 条有效成绩，成绩日期覆盖至少 3 天。进入成绩列表并停留一秒后，App 每次安装最多请求一次。手动验收时可先快速切回计时页，再返回成绩列表，确认只有留在成绩列表时才请求。StoreKit 决定是否展示弹窗。

在「设置 → 关于 → 反馈与评价」检查原生表单。Cubegin Dev 的 Debug 构建可用 `-cubegin-show-feedback` 启动参数直达。正文、截图和选填邮箱应在同一张卡片里。截图和计数各靠一侧，在同一行底部对齐，和邮箱之间有分割线。空反馈或邮箱格式错误时，「发送反馈」应呈灰色，点击时显示具体原因。正文按 UTF-16 单元计数，iOS 表单去掉首尾空白后须在 1 至 200 个单位之间。接口接受旧客户端提交的最多 4,000 个单位。用键盘删除正文后，计数应归零。合法内容可在邮箱为空时发送。使用邮箱成功提交后，再次进入应预填同一地址。点邮箱清空按钮后，重新进入时应为空。正文下方应显示左对齐的虚线加号方格。附图应按顺序显示为等大的方形缩略图，加号紧随最后一张，选满三张时隐藏。移除任意缩略图后应能继续选图。验证接口失败后保留正文和截图，成功后清空表单。评价链接打开 App Store，网页支持入口也可独立提交。

长成绩用例通过独立的 Debug 测试会话检查计时显示上限、+2 操作和五项 Summary 长成绩，并保留截图。

单次成绩分享从「成绩详情」右上角进入。`testSingleShareRendersWithAndWithoutScramble`
用同组的当前最快成绩和已被超越的历史纪录核对分享时间、PB 标记和打乱开关，并保留预览截图。
计时页显示已保存的计时成绩时，截图后在底部居中显示「分享这条成绩」。检查按钮与打乱图、摘要无重叠。入口按成绩 ID 保留，退出系统截图预览或修改判罚后仍可分享当前成绩。点按分享或关闭、开始下一次观察或计时、切换 Tab、切换项目或分组、删除成绩会清除入口。
`testScreenshotOffersShareOnlyForStoppedTimerWithSolve` 在模拟器发送截图通知，
核对切后台返回并等待超过 5 秒后提示仍在、手动关闭、修改 +2 后分享最新成绩、切换 Tab 和再次观察清除提示，以及无成绩、观察中、计时中和成绩页均无提示。
`testScreenshotDoesNotOfferShareAfterManualEntry`
检查手动录入后的截图。真机验收时分别开启和关闭全屏预览，用系统按键截图。全屏预览停留超过 5 秒再返回，确认入口可用、截图照常保存。
当前个人最佳的分享图显示居中的奖牌和彩纸。
平均成绩详情的右上角可以分享。检查平均值、三张概要卡片（最快单次、最慢单次、标准差）和逐条成绩与详情一致，
以及最快、最慢高亮与详情的 DNF 设置一致。平均成绩导出为一张 PNG。Ao50 及以下默认显示成绩列表，左下角可关闭。
Ao100 及以上只显示概要。同项目、分组和平均类型的当前最佳平均显示与单次 PB 相同的奖牌和彩纸。
`testAverageShareMatchesDetailSolves` 核对 Ao5 和 Ao12 的成绩顺序、开关及 PB 标记，并检查已被超越的 Ao5。
统计页右上角可以分享当前项目和分组。趋势和时间分布沿用图表的范围设置，趋势沿用平均线选择。
在 iPad 上检查多盲录入和编辑面板居中。统计分享预览在 iPad 和 Duo 内屏保持图片居中，保存与分享按钮对齐弹窗右下角。Duo 半展开横屏以实际占用的半屏弹窗为准。Duo 外屏有独立状态栏时，标题居中，保存与分享按钮在右侧竖排，避开相机和状态图标。

同一窗口和方向下，对照单次、平均和统计分享的保存与分享按钮。圆形按钮大小一致，紧凑高度下按钮和图标一起缩小。Duo 外屏统计分享的按钮沿右侧导航中心线竖排，宽度与导航栏一致，图标为 24pt。

统计分享图的项目名和分组名默认同行，放不下时分组名独占第二行，项目全名仍过长时使用短名。
运行 `SolveFlowTests/testStatisticsShareWithLongNames` 核对长分组名预览，检查 iPad 全屏和约 691pt 浮窗的项目居中、右上角分享入口以及 Duo 外屏的分享位置。
分享图在卡片区域下方、Cubegin 标识上方显示当前分组最新一条成绩的日期和时间。
`testStatisticsShareShowsBothChartsAndTogglesThemIndependently` 核对概要、底部操作和两张图表的独立开关。
`testMegaminxShareKeepsBottomControlsVisible` 核对五魔方长图在固定预览区内按比例显示，
打乱按钮在左，保存和分享按钮在右，三个圆形 Liquid Glass 按钮同一行可见、可点。
切换打乱后操作栏位置稳定。投影仅用于预览。
点「保存图片」允许添加照片后，在系统照片里检查保存的 PNG。拒绝授权时，检查设置提示。
用 `-cubegin-preview-score-share-megaminx` 复查五魔方长图，打乱以原有的七组逐行显示，每组一行，整块居中、各行左对齐。
检查导出的 PNG 时，核对公式与成绩详情一致，并查看打乱图的格线、色块和留白。
模拟器 Debug 构建也可加 `-cubegin-preview-score-share` 直接打开单次 PB 样例，便于迭代排版。
用 `-cubegin-preview-score-share-longest` 搭配 `-app.language` 和语言值（`zh-Hans`、`zh-Hant`、`en`、`ja`、`ko`），
可以复查各语言里最宽的项目名。项目和单次标签在顶部同一行居中，分享图应保留完整的训练名称。
PB 奖牌位于项目和成绩之间，彩纸分布在奖牌与成绩的左右两侧。检查浅色与深色外观的文字可读性，并核对彩纸没有盖住正文。
记录日期和 `HH:mm` 时间在成绩下方同一行居中。

```sh
xcodebuild -project Cubegin.xcodeproj -scheme CubeginApp \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES test

xcodebuild -project Cubegin.xcodeproj -scheme CubeginApp \
  -destination 'generic/platform=iOS' -configuration Release \
  CODE_SIGNING_ALLOWED=NO build

swift test --package-path ../..
```

也可在 Xcode 选中 `CubeginApp` 和已安装的 iOS 模拟器后按 ⌘U。命令中的模拟器
名称可换成 `xcrun simctl list devices available` 列出的设备。只运行 UI 测试时，
在上述 `xcodebuild test` 命令加上 `-only-testing:CubeginUITests`。

[仓库 CI](../../../.github/workflows/apple.yml) 在 PR、推送到 `main`、合并队列及手动触发时运行。
CI 使用 arm64 macOS 和 Xcode 26.2。iOS Release 和模拟器测试构建复用同一份 XCFramework。
两组 iPhone 17 Pro 模拟器检查下载同一份 App 和测试产物，在各自 runner 上串行执行组内用例。
需要时安装 iOS 26.2 runtime 或创建对应机型。测试结果分别以
`app-test-results-simulator-a` 和 `app-test-results-simulator-b` 上传，保留 14 天。
设备构建用于验证编译和链接，安装及交互见下方。分组、重跑及计时见[CI 验收](../../../docs/ci.md#ios-模拟器分组)。

## 界面一致性与布局必验清单

新增或修改界面时，先找出应用里承担同类任务的页面和组件。交付时记录对照页面、
实际验证的设备和窗口状态，以及未覆盖的场景。

- **先找参照，再实现**：检查现有的分段切换、项目选择、列表行、排序柄、选中标记、工具栏和弹层。交互相同且样式契约一致时复用同一个组件或布局规则，例如项目和成绩类型共用 `CapsuleSegmentButton`，辅助公式方向和平均成绩详情内的单次成绩共用 `averageResultTileStyle`，分组和辅助公式共用 `ListReorderHandle`。需要共享一套样式时，把规则放在共同组件里。
- **新旧场景并排验收**：在同一设备、窗口尺寸和状态下，对照文字基线、边距、间距、字号、图标尺寸和颜色，分别验证默认、选中、展开、排序及不可用等实际存在的状态，再点按或拖动确认行为一致。系统安全区或任务差异导致的有意变化，在验收记录里说明原因。共享组件有改动时，回看受影响的现有页面。
- **可测的布局关系写入回归**：入口是否可点、同一行上的对齐、面板边界等能稳定断言的行为，优先补到已有 UI 测试里。外观细节用同尺寸截图对照。

顶栏、项目选择器或弹层变更还要完成对应的设备检查：


- **成对入口**：对照项目图标和 ✨ 的垂直中心及可见图标到各自可用内容边缘的距离。计算留白时区分图标和点击区，并考虑系统安全区、iPad 窗口按钮、Duo 折痕和状态栏。分别点按两侧，确认操作正确，入口隐藏时不会把另一项移动到它原来的位置。
- **窗口与长文案**：顶栏变更覆盖 iPhone 受影响的方向、iPad 全屏与窄窗口、Duo 受影响的外屏和内屏姿态。iPad 顶部 Tab 仍可见时把窗口缩到接近切换布局的宽度，用测得最宽的训练项目检查单行省略、图标和箭头仍可见、按钮可点，列表与辅助功能保留完整名称。
- **弹层**：在受影响的窄窗口或折叠姿态检查 Popover 和 modal 的轮廓、关闭入口、内容滚动及最后一项可达。对照实际截图确认面板落在窗口内。调整分段、选中勾号或展开箭头时，检查窄窗口内与文字的比例，以及收起和展开两种状态。

## 模拟器与交互验证

在 iOS 26 和 27 模拟器上运行 `testResultsSyncShowsRetryAfterAnOptInError` 和 `testResultsSyncShowsTheLastSuccessfulTimeAndCanRefresh`，检查重试和刷新图标与同步开关的右缘对齐。用例使用模拟同步状态，无需登录 iCloud。

冷启动后，从计时页首次进入「设置」或「成绩」，检查设置分组标题和成绩类型切换项的位置
用灰色占位保留，表单或真实成绩就绪后替换占位。成绩类型栏最多显示三个同款圆条，
每个成绩占位行用左长右短两个圆条保留行高。
设置骨架只显示一到两个分组，上下滑动时占位保持原位。返回再切入时保留已加载页面。计时页可用且空闲后
会预读当前分组的首批成绩。验证时在首次切页前也按住起表，确认计时输入和停止正常。
`SolveFlowTests.testFirstTabLoadingRevealsContentAndSubsequentVisitsReuseIt`
在测试中延长占位显示时间，以便断言首次和再次切入的界面。

将成绩切到 Ao5 或统计，来回切换标签检查视图保留。保存一次计时后进入成绩，确认显示当前项目单次列表的第一条。单次列表已滚到下方时也要置顶。在成绩列表切换项目回到新项目的单次第一条，在统计页切换项目应保留统计视图，包括新项目暂无成绩的情况。

从 Ao5 和 Ao12 各打开一条平均成绩，经过计时页返回后确认仍显示同一组单次成绩。从平均详情打开其中一条单次，同样切换 Tab，确认仍显示该成绩，返回上一级可见原平均详情。统计页切回后检查滚动平均数据仍可用。
在平均详情点按「最快单次」和「最慢单次」，核对打开的成绩和概要一致。将一条成绩标记为 DNF 后重新打开平均详情，检查最慢单次指向该 DNF 成绩。

Debug 构建传入 `--measure-picker` 可按默认动态字体逐项测量中英文项目按钮。
结果写入模拟器 App 容器的 `Documents/picker-widths.json`，包含 220 条记录。
`compactPicker` 和 `regularPicker` 包含选中态图标、训练文案、箭头及最小点击宽度。
窗口控制区、工具栏系统留白和辅助公式图标占位需另计。分别在 iPad 全屏和约 697 pt 宽、仍显示顶部 Tab 的浮窗运行 `PadChartTests/testPadTopBarKeepsLongTrainingProjectAccessible` 和 `PadChartTests/testPadTopBarKeepsMegaminxTrainingProjectAccessible`。两条用例分别选择四阶的 `RLDX center solved` 和五魔方的 `last slot + last layer`，检查项目与 Tab 的间距、可点按和完整可访问性名称。全屏检查完整标题，浮窗检查按钮留出部分标题宽度，并通过截图确认单行省略。

用 `testLandscapeLongestTimerAndSummary` 和 `testPadTimerKeepsItsCenterThroughLongSolve` 验证 10 小时自动停表、读数居中与罚时操作。用 `testMultiBlindVoiceIsIndependentOfInspection` 和 `testEnglishVoicePreviewWithRemindersOff` 验证报时开关仅在语音报时页显示、观察关闭时仍可试听、返回再进入时开关状态不变。真机分别在静音开关开、关时试听并核对观察和多盲报时，检查耳机、来电中断及播放结束后的媒体混音。

切后台后用 `testRelayInspectsOnceBeforeTiming` 核对观察取消、正式计时继续和正常保存。用 `testMultiBlindReturnsAtLimitAndKeepsDraft` 核对后台超时返回后直接录入、再次切后台保留还原数与罚时。单测覆盖计入离开时长、保留观察判罚、跳过已错过的报时以及到钟只生成一份草稿。

多盲用 `TimerModelTests` 的 `multiBlind` 用例验证每 10 分钟报时、关闭语音后到时停表、增减数量、100 条打乱恢复、DNF、罚时累加及撤销、罚时后超过 60 分钟、毫秒存储与整秒排名、跨数量排名。运行 `SolveFlowTests/testMultiBlindResult`、`testMultiBlindLimitAndDiscard` 和 `testMultiBlindManualEntry`，分别核对中文停表与详情、到时放弃、英文手动录入与统计。用 `testMultiBlindCountInputs` 检查三个数字输入框、罚时上限和按钮状态。用 `testMultiBlindLeaderboard` 核对当前分组前 12 名、并列跳号及点击进入详情。用 `testMultiBlindStatisticsShare` 核对统计分享预览的有效次数、首名成绩、保存与分享入口，以及图表开关是否隐藏。模拟时间仅在有 UUID 隔离会话的 Debug 构建中生效。用 `timerVoiceClipsDecode` 核对包内观察和多盲共 32 段中英文报时音频的解码、采样率和声道数，用 `testMultiBlindVoiceIsIndependentOfInspection` 核对关闭观察时的音色切换、播放和停止，用 `testEnglishVoicePreviewWithRemindersOff` 核对两个开关关闭时仍可试听，退出后保留关闭状态。真机另核对扬声器和耳机可听性。

在 iPhone 上运行 `SolveFlowTests/testRelaySwitch`，检查重复配置下的「切换」、列表选中状态和切回标准项目。通过隔离成绩检查有摘要的单项连拧使用右侧方形按钮。配合 `testRelayEntryPointsInChinese` 核对空分组的满宽按钮和数量，以及英文正阶与中文单项 ×100 的打乱入口、列表滚动、关闭重开后公式不变。用 `testMegaminxRelayScrambles` 核对五魔方横竖屏均保留七行、图文不重叠且单项隐藏项目名。用 `testRelayScrambleRotation` 对照 iPhone 和 iPad 横竖屏的同一组打乱，检查内容宽度低于 500pt 时图在下方，达到 500pt 时图在右侧，旋转不改变公式。用 `TimerModelTests/relayScrambleBatch` 验证正阶顺序、训练 ID 和整组预加载。用 `testRelayTimingAndHistoryWithoutOpeningScrambles` 验证三阶 ×100 不打开列表直接起停表，保存后从成绩详情打开整组打乱和图。用 `testRelayManualEntryAtDisplayLimit` 核对正阶连拧手动录入 `9:59:59.999`。用 `TimerModelTests/relayGroupSelection` 验证不同连拧的分组隔离和再次进入时的分组恢复。

在 iPhone 上运行 `SolveFlowTests/testRelayLongTrainingLabels`，检查中英文连拧列表中这两个项目和三阶 CFOP 的同名英文项目。核对默认字号下的单行短名、次数角标和底部按钮，确认旁白标签包含完整项目名称和次数。

App 命令在 `apps/ios/` 执行。正式运行 scheme 是 CubeginApp。

```sh
xcodebuild -project Cubegin.xcodeproj -scheme CubeginApp \
  -destination 'generic/platform=iOS Simulator' \
  -configuration Debug CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES build
```

定向运行时用 xcrun simctl list devices available 获取设备 UUID，以
platform=iOS Simulator,id=<UUID> 作为 destination。在 Xcode 27 使用 Device Hub
显示设备窗口；老版本的 Simulator.app 路径不适用于当前安装。

Core 更新后至少执行：独立包消费者测试、正式 App 新构建、模拟器
运行。不要用没有 SDK 的 Preview 工程通过构建来证明核心接入成功。

手动检查真实打乱和 SVG 显示、项目切换、开始/停止、成绩重启后保留、切后台取消观察与保留已开始的计时、
错误提示以及 Cross 输出。检查 iPhone/iPad 尺寸、横竖屏、浅色/深色、字体放大、
VoiceOver 和降低透明度。计时器核心状态改变时应补充独立时钟/存储验证，避免只测视图。

host SwiftPM 测试验证 SDK 调用与消费；模拟器截图验证特定运行画面；签名真机运行、
设备渲染、完整交互验收和发布均为独立结果，不可相互替代。

## 开屏视觉调试

Debug 安装后，先终止 App，再用以下命令启动即可持续停留在开屏：

```sh
xcrun simctl terminate booted io.github.deweyou.cubegin
xcrun simctl launch booted io.github.deweyou.cubegin --hold-launch-screen
```

通过 `xcrun simctl ui booted appearance light` / `dark` 比较两种外观。
移除参数并重新启动即恢复一次性动画和自动进入计时页；Release 不启用停留模式。

## 系统启动画面

本地模拟器也需要临时签名：未签名包会被 SplashBoard 以资源安全校验错误 -67056
拒绝生成启动快照，出现黑屏。这与 SwiftUI 动画首帧是不同阶段。上面的构建命令使用
本地 ad-hoc 签名，不需要开发者账号或真机签名配置。

可用 `xcrun simctl launch --wait-for-debugger booted io.github.deweyou.cubegin`
暂停 App 代码，单独检查系统静态启动画面；检查后 terminate，再正常 launch。
启动页 PNG 可用 `xcrun swift scripts/generate-launch-images.swift "$PWD"` 从原 SVG
重新生成，保持布局与 LaunchView 一致。

## 多尺寸开屏检查

检查 iPad 横竖屏（含倒置）以及 Duo 合拢、半展开、展开状态；每种状态分别检查系统
静态页、`--hold-launch-screen` 和正常冷启动，并切换深浅色。系统页与动画页都应按
完整窗口居中，不能只检查动画最终截图。系统页可用暂停调试器的方法单独观察。
Duo 多显示器截图要明确选择当前屏幕，不能默认读取外屏：先用
`xcrun simctl io <UUID> enumerate` 确认 Screen ID。验证范围和未完成项见 docs/status.md。

## 本地真机安装

本地调试默认安装 **Cubegin Dev**。独立的 Bundle ID `io.github.deweyou.cubegin.dev`
为它创建单独的成绩和设置容器。普通 Cubegin Dev 使用本机设置。下方专用签名构建可以验证 Dev 的 iCloud 设置和成绩同步。

Xcode 需登录开发者账号并完成 Apple 要求的协议更新，设备需配对并启用开发者模式。
用 `xcrun devicectl list devices` 获取 UDID。在 `apps/ios/` 下将命令中的
`<UDID>` 和 `<TEAM_ID>` 替换为实际值，然后构建：

```sh
xcodebuild -project Cubegin.xcodeproj -scheme CubeginApp \
  -destination 'platform=iOS,id=<UDID>' -configuration Debug \
  -derivedDataPath /tmp/cubegin-ios-device-dev -allowProvisioningUpdates \
  DEVELOPMENT_TEAM=<TEAM_ID> \
  PRODUCT_BUNDLE_IDENTIFIER=io.github.deweyou.cubegin.dev \
  'INFOPLIST_KEY_CFBundleDisplayName=Cubegin Dev' CODE_SIGN_ENTITLEMENTS= build
```

安装前核对实际产物的 Bundle ID 和显示名称。两项分别是
`io.github.deweyou.cubegin.dev` 和 `Cubegin Dev` 时，再安装并启动：

```sh
dev_app=/tmp/cubegin-ios-device-dev/Build/Products/Debug-iphoneos/cubegin.app
test "$(plutil -extract CFBundleIdentifier raw -o - "$dev_app/Info.plist")" = io.github.deweyou.cubegin.dev &&
  test "$(plutil -extract CFBundleDisplayName raw -o - "$dev_app/Info.plist")" = 'Cubegin Dev' &&
  xcrun devicectl device install app --device <UDID> "$dev_app" &&
  xcrun devicectl device process launch --device <UDID> io.github.deweyou.cubegin.dev
```

签名构建、安装成功、启动成功与真机画面或交互验收应分开记录。

### iCloud 成绩同步验证

本地开发验收使用 Cubegin Dev App ID。开发签名须启用 CloudKit、iCloud 键值存储，并关联
`iCloud.io.github.deweyou.cubegin.sync-prototype` 容器。按上面的真机构建命令，
将空的 `CODE_SIGN_ENTITLEMENTS=` 替换为以下两个构建参数。

```sh
CODE_SIGN_ENTITLEMENTS=Cubegin/CubeginResultsSyncDev.entitlements \
'OTHER_SWIFT_FLAGS=$(inherited) -D CUBEGIN_RESULTS_SYNC'
```

正式候选用同一 TestFlight build 在两台真机验收，先确认签名使用正式容器，且 CloudKit Production 已部署 `CubeginResult` 记录类型和 Bytes 类型的 `payload` 字段。App 将成绩和分组分别存放在私有数据库的 `CubeginResultsV1` 和 `CubeginResultsV1Metadata` 区域。

两台已登录同一 iCloud 账号的测试设备分别预置一条不同的测试成绩。打开「设置 → 通用 → 同步」，
验证首次合并、编辑罚时、离线删除后重试，以及更换 iCloud 账号后本机成绩保留。先核对测试设备和专用容器，
再打开开关。两台设备都显示测试成绩后再验证删除。在其中一台设备改分组名称、拖动分组、设为默认组，
再选择辅助公式方法并调整解法顺序。在另一台设备确认这些改动。分别选择不同的项目，同步并重新打开 App，确认两台设备各自保留原来的选择。改变主题或报时设置，确认两台设备会同步。
关掉一台设备上的开关，确认它仍可本地修改设置和成绩，并停止接收另一台设备的新修改。重新开启后验证本机离线修改传到另一台设备。
在新设备打开空的成绩页并保持当前页面，待另一台设备上传完成后，确认新成绩在下一轮前台同步完成时自动出现。
已有成绩时，在成绩页保持当前列表并等待本轮同步完成。看到「iCloud 成绩有更新」后，确认旧成绩仍在原位。点「刷新」，确认列表显示本机已经同步的成绩。

模拟器用 Debug 启动参数 `--preview-icloud-error` 或 `--preview-icloud-success`，可以从「设置 → 通用 → 同步」检查同步中、错误、成功时间和刷新。用 `--preview-icloud-upload` 检查上传状态右侧的计数及下方的进度条，关闭同步后确认上传提示消失。计数以这一轮待上传的成绩和元数据记录为单位。用 `--preview-icloud-account-error` 检查长错误文案换行时刷新图标是否与首行居中，并在系统最大字号下核对应用字体尺寸。
用 `--preview-icloud-late-results` 模拟首次拉取为空、第二次才收到成绩。界面测试验证后台同步在停留页面时收到成绩并展示。
同一个预览带已有成绩时，界面测试验证同步完成后先提示刷新，点按后才显示新成绩。分页单测用 8,126 条成绩检查首屏、下一页、滚动平均跨页窗口和分组筛选，并核对待刷新期间本机编辑和云端成绩隔离。
上传每批最多 100 条。CloudKit 回报请求超限时拆半重试。收到每批结果后，按实际保存或解决冲突的记录数推进计数。批内失败的记录留待重试，下一轮跳过已处理的记录。
单测用内存服务验证成绩和分组的合并、偏好同步、分批进度、冲突重试和超限拆批，全程使用临时成绩文件。模拟第二批分组上传中断，确认未发送成绩，重试时先补齐分组再上传成绩。模拟只有成绩、缺少组名的旧数据，验证重新导入能恢复占位组名，保留手动命名，并接受稍后到达的用户改名。
本机升级测试从两种旧版 JSON 格式迁入 SQLite，检查成绩、分组顺序、罚时、导入撤销、同步版本和删除标记。覆盖迁移失败后重试、写入事务回滚、再次启动跳过已完成迁移，以及大批迁移后只更新变更行。

## 真机验证故障诊断

在忽略提交的 `apps/ios/TelemetryConfig/` 中放置配置，也可通过
`CUBEGIN_TELEMETRY_CONFIG_DIR` 指定目录。Dev 和正式版使用独立的 Firebase 项目、
GA4 属性和 Sentry 项目。

| 构建 | Firebase 配置文件 | Sentry DSN 文件 |
| --- | --- | --- |
| 真机 Debug（Cubegin Dev） | `io.github.deweyou.cubegin.dev.plist` | `io.github.deweyou.cubegin.dev.sentry-dsn.txt` |
| 真机 Release（Cubegin） | `io.github.deweyou.cubegin.plist` | `io.github.deweyou.cubegin.sentry-dsn.txt` |

构建脚本按构建类型和 Bundle ID 选择配置，模拟器构建不打包配置。正式 Release 归档
或显式指定配置目录时，匹配的两个文件缺一都会中止。普通 Release 编译检查可以省略两份配置。
发布时设置实际的 App 版本和构建号。

按[本地真机安装](#本地真机安装)安装 Debug 版后，显式开启该次启动的诊断并启用 GA DebugView。

```sh
xcrun devicectl device process launch --device <UDID> --terminate-existing -- \
  io.github.deweyou.cubegin.dev -cubegin-telemetry-qa -FIRDebugEnabled
```

导入无效备份，在 GA4 DebugView 确认 `operation_failed`。用测试数据验证写入失败，
确认 GA4 同时记录失败，Sentry 的 `device_qa` 环境收到对应的非致命诊断。
核对两端手动错误都带有 `operation`、`reason` 和 `impact`。
核对 GA4 事件参数 `app_build` 与安装包的 `CFBundleVersion` 一致。
在 DebugView 查看 `operation_performance`，按参数 `operation` 核对各项记录。
完全退出后重新启动，等待计时页可操作，确认收到一次 `launch_to_timer_ready`。
切换项目、主动换打乱并完成一次计时，确认 `scramble_preparation` 的触发来源、缓存命中、
项目切换标记和当前项目 ID，以及 `scramble_diagram_ready` 的准备路径。
核对 `duration_ms` 为数值，事件参数中没有打乱或成绩内容。
打开统计页并切换分组，核对 `statistics_ready` 的两种触发来源和成绩量分桶。
使用尚未完成首次同步的 Dev 安装验证 `icloud_sync`，先在离线时触发失败，再联网重试。
检查 `outcome`、失败分类、网络类型以及本地和远端数据量分桶。
首次成功前的尝试使用 `sync_phase=initial`，首次成功后的尝试使用 `sync_phase=subsequent`。
在专用验证构建中触发测试崩溃后重启，确认 Sentry 收到崩溃。发布归档保留并上传匹配的 dSYM，
上传令牌配置在发布环境中。核对诊断中的设备 ID 与连点五次「版本」复制的值一致，再检查上报只包含预期字段。
发布前核对 Xcode 归档的隐私报告及 App Store Connect 隐私声明。

首次共享提示、「关于 → 隐私」入口、共享开关和行内政策链接由 `SolveFlowTests.testFirstLaunchSharingChoiceAndPrivacySettings` 验证。模拟器默认显示隐私页开关，网络上报关闭。用启动参数 `-cubegin-show-telemetry-consent` 预览首次共享提示。「关于 → 版本」按 `1.0.0(5)` 的格式显示安装包的版本与构建号。界面用例 `SolveFlowTests.testVersionCopiesHiddenDeviceIDOnFifthTap` 检查显示格式，并验证连点五次复制设备 ID。

## 产品埋点验证

按[真机验证故障诊断](#真机验证故障诊断)中的启动命令打开 Cubegin Dev，附加 `-cubegin-telemetry-qa-consent` 以使用本机共享选择。实际操作功能，在隔离的 GA4 DebugView 核对事件名称、触发次数和参数。涉及 UID 时，另外核对该事件原始上传数据中的 `user_id`。

核对以下操作的事件次数与[字段约定](architecture.md)，使用测试昵称并检查事件不含昵称、原始连拧 ID、打乱、成绩或分享内容。

- 切入工具页，进入 PK，分别测试零轮退出、完成指定轮次、提前结算和无限轮次手动结束。每局一次 `start`，零轮退出只报 `abandon`，有战报时只报一次 `settle`。再来一局记录 `source=replay`，返回设置、保存重试和查看历史不增加结算数。
- 分别从当前战报、历史战报、单次、平均和统计发起分享并取消。核对 `share/request` 的来源和次数。相册写入失败不报 `save_image`。检查 PK 读写异常分类和双向打乱图的 `diagram_source`。
- 从设置分别进入界面配色和魔方配色，检查各有一次 `feature_used`，其中 `feature=settings`、`action=open`、`setting` 分别为 `app_palette` 和 `puzzle_palette`。切换主题只记一次 `change`，重复点选不增加事件。
- 魔方配色中选 N 阶魔方，直接完成、换色后取消均不记录保存。换色后完成记录一次 `save`。恢复默认后先取消，再重新恢复默认并完成，只记录一次 `reset`。核对两次写入均为 `setting=puzzle_palette`、`puzzle_family=cube`，参数无面名、RGB 和配色明细。
- 切换成绩确认方式，核对每次变更各有一条 `feature_used`，其中 `feature=settings`、`action=change`、`setting=solve_confirmation`，`previous_value` 和 `setting_value` 对应 `auto_save`、`prompt` 或 `minimal`。重复点选和云端回写不产生变更事件。弹窗确认成功每次只报一条 `solve_saved`，等待确认、放弃和保存失败均不报。
- 保存两类连拧及多盲，核对 `solve_saved` 的项目及录入方式。分别切换多盲报时与声音，检查改前、改后值，重复试听同一声音不应产生变更事件。

在 Duo 外屏、半折内屏、完全展开内屏和缩小的内屏窗口各完成一次计时或打开成绩列表。在 iPad 横向全屏、分屏和窄高浮窗重复操作。逐条核对 `solve_saved` 或 `solve_list_viewed` 的 `ui_layout`，确认切换形态后的首条事件使用新的值。核对后台 `icloud_sync` 性能事件省略该字段。需要用报表按形态筛选时，将 `ui_layout` 注册为 GA4 事件级自定义维度。

验证跨设备埋点时，Cubegin Dev 同时使用专用 CloudKit 容器与隔离的 Firebase、Sentry 项目。使用[成绩同步验证](#icloud-成绩同步验证)中的签名授权与编译参数，保留 Firebase 包自己的编译条件。用新安装覆盖已有共享 ID、首次创建、离线超时后恢复三种情况。核对自动 `first_open`、`session_start` 实际出现的时机，以及原始数据中的 `user_id`。核对取消共享、关闭 iCloud 同步及切换 iCloud 账号时的身份切换。

正式构建使用容器 `iCloud.io.github.deweyou.cubegin`。发布前给正式 Bundle ID 关联此容器，并在 CloudKit Production 部署 `CubeginAnalyticsIdentity` 记录类型及字符串字段 `uuid`。正式版的成绩同步使用同一正式容器的私有数据库。Cubegin Dev 使用自己的专用容器。GA4 的 `cube_event`、`inspection_voice` 和 `include_dnf_in_worst` 使用事件级自定义维度。

### 2026-11-22 Cubegin Dev 验收

- 实际计时、查看成绩列表和统计、导入 DCTimer 后，DebugView 各收到一条 `wca_inspection_started`、`solve_saved`、`solve_list_viewed`、`statistics_viewed`、`dctimer_import_started` 和 `dctimer_import_completed`。SDK 日志核对了各事件的预期参数。
- 全新模拟器安装模拟 CloudKit 在 100 毫秒返回共享 UID。Firebase 上传的 `first_open` 和 `session_start` 均无 UID，随后上传的 `statistics_viewed` 带有预期 UID。其余五个业务事件已确认入站，原始上传数据中的 UID 尚未逐条核对。
- 模拟 UID 在 3.5 秒返回时，App 等满 1 秒后开启采集，UID 到达后没有重发两条自动事件。一台签名 Dev 真机成功读取并设置 CloudKit 共享 UID。真机全新安装及两台真机核对共享 UID 仍待验收。

### GA4 性能报表

App 直接上报 `operation_performance`。收到事件无需在 GA4 后台创建同名事件。上线前先在隔离的
Dev 属性核对[真机验证](#真机验证故障诊断)中的触发和参数。事件含义见[操作性能](architecture.md#操作性能)。

如果在 GA4「探索」中按参数查看，到「管理 → 数据展示 → 自定义定义」补齐以下定义。
同一属性里按参数名复用已有定义，例如 `operation`、`reason` 和 `app_build`。

| 类型 | 参数 |
| --- | --- |
| 事件范围的自定义维度 | `operation`、`outcome`、`sync_phase` |
| 自定义指标 | `duration_ms`，单位选毫秒 |

需要在 GA4 界面按网络、数据量或打乱项目拆分时，再注册相应参数。注册后通常需要 24–48 小时才能用于报表。
[GA4 自定义定义](https://support.google.com/analytics/answer/14240153) · [自定义指标](https://support.google.com/analytics/answer/14239619)

要从上线首批样本计算 P50、P95 和样本量，在发布前确认生产属性已启用 BigQuery 导出。
直接从导出的 `event_params` 读取参数，按构建版本和 `operation` 分组计算成功操作耗时。
同步成功率筛选 `operation=icloud_sync`，按 `sync_phase` 分组，用成功次数除以成功与失败次数之和。
按需用网络类型和数据量分桶拆解结果。开启成绩同步并同意共享诊断与使用数据时，正式构建会记录同步事件。
[BigQuery 导出配置](https://support.google.com/analytics/answer/9823238) · [导出字段](https://support.google.com/analytics/answer/7029846)
