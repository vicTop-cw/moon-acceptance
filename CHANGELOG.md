# CHANGELOG

本文件按版本记录。每条含**验证证据**与**遗留风险**。

## v0.1.17 — 2026-12-22（P5 增强批：report/CLI/contract/evidence 四方向 + exec 边界补强）

### 新增

- **report 渲染 P2 字段**（3d67c2e）：`to_json` coverage 补 `kind_counts`（7 类判据覆盖矩阵，只渲染非零项，`kind_name_at` 函数化避开 MoonBit Array const 限制）+ verdicts 补 `waived_at`（Waived 项携带豁免登记时间）；2 个渲染测试。
- **CLI 渲染 P2 字段**（b9ff7db）：`format_explain` 对 Waived 项携带「豁免至=」（Pass/Skip/Fail 不渲染）+ `format_coverage` 对非零 kind_counts 追加「判据种类 command×2 file×1」摘要（全零不追加避免噪音，`join_str` 内联不依赖 report 层）；3 个渲染测试。
- **contract DSL 别名归一化**（b9c0daa）：`parse_kind` 加 cmd/exists/http-status/metric-value/content/jsonpath；`parse_severity` 加 critical/block→blocker、warn/warning/must→major、nit/trivial/info→minor；`parse_compare` 加 ge/>=→gte、le/<=→lte、equal/==→eq；主名回归 + 未知名仍报错（不静默降级）；3 个别名测试。
- **证据时效管理**（8c34542 + e15a0e8）：`EvidenceStore::stale_ids(store, now)` 列出比 now 更旧的证据 id——非时钟实现（与 waived_at 同纪律，now 调用方注入 ISO-8601，纯字符串字典序）；口径 observed_at 空 ⇒ stale / < now ⇒ stale / >= now ⇒ fresh；只读不改集合。CLI 接入 `collect_max_expires`（契约最晚豁免到期日）+ check 主流程点名过期证据供人工复核。3 个时效测试。
- **exec 边界测试补强**（cfd2272/b4facb2/5c44673）：CommandExists/Http/Metric 各 3 例边界（空 program/目录路径/空解析、空 url/状态码不符/空 body、空 path/no-number/阈值边界）。
- **ROADMAP P5 章节**（37b3ba4/38129b3）：已落地增强记录（P2 字段渲染 + DSL 易用性 + 证据时效 + exec 补强）。

### 验证证据

- `moon test --target js` 197/197 全绿；`moon test --target native` 197/197 全绿；`moon fmt --check` PASS；`moon check --deny-warn` PASS。
- 全部增强守 P4 边界（不越「明确不做」清单）：证据时效只点名供人工复核不自动判红；非时钟实现与 waived_at 同纪律。

### 遗留风险

- `check_meta_goals.py` 是 schema 复刻而非真源——FIST-Mbt 恢复 `_bughunt_patrol.py` 后应切换回借用模式（文件头已声明）。
- P1 主仓侧 omega 语料导入路径留方案给 owner（不碰主仓已跟踪文件纪律）。

## v0.1.16 — 2026-12-22（监工巡检批：P0 质量加固 + P1 Omega 集成 + P2 判定内核硬化 + 发布）

### 新增

- **P0 质量加固**：core 判定内核补测 6 例至 18（skip>wavier 优先级 / waiver=false 穿透 / 空豁免理由默认文案 / 混合状态计数 / evidence_id 仅 Pass 非空 / 无结果 fail 理由）；BUG-40..44 修复逐条验证在位（--help 出路 / README 退出码 / Omega JSONL 追加 / Markdown 反斜杠 / strip_path_quotes）。
- **P1 Omega 集成**：`to_omega_json` 兼容验证 2 例（单行 JSON 可作 SpecRecord.content / waived 必带 reason）；`omega-integration-mapping.md` 定稿 §3.2/§3.3——fist-mbt 侧字段对表实测结论（SpecRecord.content 自由文本，推荐路 A 零结构改动导入）+ omega_verify 读入方案。
- **P2 判定内核硬化**：① Coverage 加 `kind_counts`（7 类判据覆盖矩阵，judge 按契约声明计数）；② verify_chain 补孤儿证据检测（证据存在但无判定引用 ⇒ 点名供人工复核，2 测试）；③ Verdict 加 `waived_at`（Waived 取契约 expires 派生，非时钟实现，2 测试）。

### 验证证据

- `moon test --target js` 177/177 全绿；`moon fmt --check` PASS；`moon check --deny-warn` PASS。
- 变异对照 MUT-1（交换 skip/waiver 分支顺序）红 1 条验证新测试真在看。
- native 后端 LNK1561 为 Windows 工具链环境性（vsql-mbt/FIST-Mbt 对照同红，非本仓代码）；CI（Ubuntu）native 臂不受影响。

### 遗留风险

- `check_meta_goals.py` 是 schema 复刻而非真源——FIST-Mbt 恢复 `_bughunt_patrol.py` 后应切换回借用模式（文件头已声明）。
- P1 主仓侧 omega 语料导入路径留方案给 owner（不碰主仓已跟踪文件纪律）。
- P3 发布版本 0.1.16（延续 CHANGELOG 序列；moon.mod 此前停 0.1.0 为历史遗留，本次对齐）。

## v0.1.15 — 2026-12-20（自主迭代第十六轮：语料追加分隔 + Markdown 反斜杠 + PATH 引号）

### 修复

- **Omega 语料追加补分隔（BUG-42）**：`append_line` 在既有内容末行无换行时先补一个 `\n`
  再写新记录。旧实现直接拼接，产出 `{"prev":1}{"schema":"omega-corpus/v0.1",…}` ——
  两个 JSON 对象黏在同一行，整份 JSONL 从此两行都读不回来。语料可能由别的工具或人手写过，
  末尾有没有换行不是本工具能假定的；「追加一行」是语料可解析的前提。
- **Markdown 单元格先转义反斜杠（BUG-43）**：`md_cell_escape` 增加 `\` → `\\`。
  旧实现只把 `|` 写成 `\|`，单元格里原本的 `a\|b` 于是变成 `a\\|b`——CommonMark 把
  `\\` 读成字面反斜杠、剩下那个 `|` 仍是列分隔符：该行多切一列，证据列被挤空。
  理由里真会带反斜杠（被验收文件正文、Windows 路径）。
- **PATH 成对双引号先剥（BUG-44）**：`which_candidates` 新增 `strip_path_quotes`。
  Windows 的 PATH 允许 `"C:\Program Files\tool"`（含空格目录的官方写法，系统自己也会写）；
  不剥引号时拼接结果里的引号成了文件名的一部分，`is_file` 为假，装在带空格目录里的命令
  被 `command-exists` 判成「不存在」（假红）。只剥成对且紧贴两端的引号，畸形段原样保留。

### 测试

- 总数 162 → **165**：`report/report_test.mbt` 新增 `markdown_escapes_backslash_before_pipe`；
  `exec/runtime_wbtest.mbt` 新增 `which_candidates_strips_surrounding_quotes`（含畸形段与
  `strip_path_quotes` 边界）；`cli/cli_wbtest.mbt` 新增 `append_line_keeps_one_record_per_line`
  （末行无换行 / 末行有换行两态，跑完删除夹具）。

### 文档

- 规格 §4.6 补「PATH 分段成对引号先剥」；§7 补「反斜杠必须先于竖线转义」；§8 的
  `--emit-omega` 补「追加保证是一整行」。README 当前状态改第十六轮并写实跑读数 165；
  `memory/bugs.md` 新增 BUG-42 / BUG-43 / BUG-44（均 FIXED，逐条带锁）。

### 验证证据（当次实跑）

- `moon check --target js --deny-warn` / `--target native --deny-warn`：0 warnings / 0 errors。
- `moon test --target js`：165/165；`--target native`：165/165（汇总行读数）。
- `moon info` → `moon fmt` → `moon fmt --check`：exit 0。
- 端到端（仓内 `temp/` 夹具）：末行无换行的语料文件追加后为两行两条记录；
  `contains: "a\\|b"` 的 Markdown 输出为 `a\\\|b`（表格未拆列）；
  `PATH` 首段写成 `"<含空格目录>"` 时 `command-exists: fakecmd` 由 fail 转 pass。
- 变异对照（仓内 `temp/` 备份源文件 → 改回旧实现 → 跑包级测试 → 还原 + SHA256 比对）：
  `md_cell_escape` 去掉反斜杠分支 ⇒ report 1 条红；`which_candidates` 去掉
  `strip_path_quotes` ⇒ exec 1 条红；`append_line` 的 `sep` 改回空串 ⇒ cli 1 条红。
  三份源文件还原后 SHA256 与备份一致，`temp/r16-*.bak` 已删除。

### 遗留风险

- 语料追加仍是「读全量 → 整体写回」，多进程并发追加同一文件会互相覆盖（单进程 CLI 无此问题）；
  需要并发追加时应改用系统级追加语义，本轮未做。
- `help` / 规格 / README 三处退出码仍是人工维护，漂移不会自动报警（同前几轮）。
- native 的 `command` / `http` 判据仍未接线（显式 fail-closed）；`moon publish` 未做。

## v0.1.14 — 2026-12-20（自主迭代第十五轮：CLI 帮助出口 + 解析层空值 fail-closed）

### 新增

- **CLI 帮助出口（BUG-40）**：`--help` / `-h` / 裸词 `help` 一律解析成 `Command::Help`，
  把用法全文（三个子命令 + 五个退出码）写到 **stdout**、退出码 0。此前 `--help` 落进
  「缺少子命令」并以退出码 3 结束——想查用法的人拿到的是一条错误，且没有任何线索指向
  用法在哪；帮助文本里也没有退出码表（退出码是契约的一部分，不该只藏在规格文件）。
  两条口径刻意分开：`--help` / `-h` **任何位置**都成立且**优先于其余参数校验**；
  裸词 `help` 只在**首位置参数**（子命令槽位）成立——否则 `check help`（契约文件恰好叫
  `help`）会被悄悄改成打印用法。无参数调用仍是退出码 3，但文案补上「（用 --help 查看用法）」。
- **`parse_fail_empty_desc_has_line` / `parse_fail_empty_kind_names_item` /
  `parse_fail_empty_severity_names_item` / `parse_fail_empty_id_has_line`（BUG-38 / BUG-39）**：
  `desc:` / `kind:` / `severity:` / `id:` 留空在解析期即带行号失败。
- **`wants_help` / `help_text`（公开 API）**：帮助判定的两条口径与用法全文各自可单测。

### 变更

- **解析层空值 fail-closed（BUG-38）**：`desc:`（值留空）走 `scalar_text(Null) = Some("")`，
  被当成「给了 desc」，解析层放行；第二道门 `validate` 才报「缺少 desc」——那条错误
  没有行号，与规格 §5「结构错误必须带行号」相反，措辞也与解析层其它错误不同源。
  现在解析期直接报 `第 N 行：验收项 <id> 的 desc 不得为空`。
- **空值与未知值分开（BUG-39）**：`kind:` / `severity:` 留空此前落到 `parse_kind("")` /
  `parse_severity("")`，报成「未知判据种类：」「未知严重级别：」——冒号后什么都没有，
  既不说哪个验收项、也不说哪一行（`line_of("kind: ")` 在值为空时必然落空）。
  现在空值单独报「验收项 <id> 的 kind/severity 不得为空」并带行号。
- **`id:` 留空补行号**：新增 `line_of_empty_key`（找「键在、值却为空」的那一行）。
  `line_of("id: ")` 在值本就为空时必然落空，错误退化成无行号。
- **测试 +7（总数 155 → 162）**：contract 4 条空值用例；cli `parse_args_help_flags` /
  `parse_args_help_word_only_in_subcommand_slot` / `help_text_lists_commands_and_exit_codes`。
- **文档对齐现状**：规格 §5 错误表补 4 行 + 「值留空 vs 值不认识」说明段；§8 子命令表补
  `help` 行与帮助三条口径；README 修**退出码口径漂移**（原文把「2」写成「参数或查询错误」，
  而 §8 里参数错误是 3、2 只表示「验收项 id 不存在」）+ 当前状态改第十五轮并写实跑读数 162；
  `memory/bugs.md` 新增 BUG-38 / BUG-39 / BUG-40 / BUG-41（均 FIXED，逐条带锁）。

### 验证证据（当次实跑）

- `moon check --target js --deny-warn` / `--target native --deny-warn`：0 warnings / 0 errors。
- `moon test --target js`：162/162；`--target native`：162/162（汇总行读数）。
- `moon info` → `moon fmt` → `moon fmt --check`：exit 0。
- 端到端：`--help` / `-h` / `help` / `check --help` 四路均 exit 0 且首行为
  `moon-acceptance · 交付验收契约与证据判定引擎`；`check temp/r15-desc-empty.yaml`、
  `temp/r15-nullkind.yaml`、`temp/r15-nullsev.yaml` 三份留空样本均 exit 3 并带行号；
  老路径全绿（library-self-check 5/5 exit 0、failing-gate exit 1、waiver-allow pass=2 waived=1、
  skip-partial pass=1 skip=1、`--formt` exit 3、无参数 exit 3）。
- 变异对照（仓内 `temp/` 备份 → 改回旧实现 → 跑包测试 → 还原 + SHA256 逐字节比对）：
  `desc` 空值护栏置 `false` ⇒ contract `parse_fail_empty_desc_has_line` 红；
  `parse_args` 的帮助短路置 `false` ⇒ cli `parse_args_help_flags` 与
  `parse_args_help_word_only_in_subcommand_slot` 红。两个源文件还原后 SHA256 与备份一致
  （`contract.mbt` `5A6A7F9B…`、`cli.mbt` `70BD1E94…`）。

### 遗留风险

- 帮助文本与规格 §8 是两份人工维护的说明——口径若漂移不会有测试发现（本轮只锁了
  「帮助里必须出现三个子命令与退出码 0/4」）。更彻底的做法是从同一份数据渲染，属于
  第二阶段候选。
- `--emit-omega` 的可选取值仍与位置参数存在天然歧义（`--emit-omega check c.yaml` 会把
  `check` 吃掉当输出路径）。规格已写明该形状，未在本轮改动。

## v0.1.13 — 2026-12-19（自主迭代第十四轮：契约 skip 全链落地 + command-exists 目录误判修复）

### 新增

- **契约 `skip` 全链落地（BUG-36）**：规格 §6 把「契约显式跳过」列为 `skip` 状态，
  但 DSL 的已知字段表里没有 `skip`——`skip: true` 直接报「验收项未知字段：skip」，
  `Skip` 这一档在实际链路上是**死代码**（只有库内 `judge(..., skipped)` 能触发）。
  现在：`criterion_keys` 收 `skip`（只认布尔）+ 三条护栏（必须给 `owner`；不得与
  `expires`/`waiver_reason` 混用；**`severity: blocker` 不允许 skip**）+ `contract.validate`
  同口径三条不变量 + `core.Criterion.skip` 字段 + `@exec.run_all_skipping`（跳过项**不执行**、
  因此无证据、也不构成断链）+ CLI `collect_skips` 接线 `judge`。
- **`command-exists` 候选必须是文件（BUG-37）**：`which_with` 此前用 `@fs.path_exists`，
  而它对目录同样为真——`command-exists: docs` 在仓根有一个 `docs` 目录时判成 **pass**，
  证据写 `found=docs`（实测）。现在 `is_file` 谓词注入（真实实现 `@fs.is_file`，
  catch 到 false），目录候选一律跳过、继续沿 PATH 找；纯逻辑因此可穷举测试。

### 变更

- **测试 +12（总数 143 → 155）**：contract `parse_skip_true_sets_flag` /
  `parse_skip_false_is_default` / `parse_skip_non_bool_rejected` / `parse_skip_rejects_blocker` /
  `parse_skip_conflicts_with_waiver` / `parse_skip_requires_owner` /
  `validate_rejects_skip_violations`；exec `run_all_skipping_does_not_execute` /
  `which_rejects_directory_candidate` / `which_accepts_file_candidate` /
  `which_does_not_trust_non_file_original_path`；cli `collect_skips_only_flagged`。
- **新示例**：`examples/skip-partial.yaml`（1 pass + 1 skip，跳过项是 http 判据——
  端到端可验证「跳过真的没发包」：证据只有 1 条）。
- **文档对齐现状**：规格新增 §3.3「显式跳过的语义约束」、§3.1 字段表补 `skip`、
  §4.6 改成「候选必须是文件」并写明目录误判、§5 错误表补 4 行、§6 阻断规则补一句、
  §6.1 补「跳过项不需要证据」、§6.2 补 `judged`/`waived` 对 skip 的口径；
  README 当前状态改第十四轮并写实跑读数 155、示例计数 4→5；`memory/bugs.md`
  新增 BUG-36/BUG-37（均 FIXED，逐条带锁）。

### 验证证据（当次实跑）

- `moon check --target js --deny-warn` / `--target native --deny-warn`：0 warnings / 0 errors。
- `moon test --target js`：155/155；`--target native`：155/155（汇总行读数）。
- `moon info` → `moon fmt` → `moon fmt --check`：exit 0。
- 端到端：`check examples/skip-partial.yaml --format markdown` exit 0（pass=1 skip=1、
  证据 1 条）；`--format json` 被 `ConvertFrom-Json` 解析（skip=1、judged=2、chain=0）；
  `--format junit` 被 `[xml]` 解析（tests=2、failures=0、skipped=1、第二个 testcase 带 `<skipped/>`）；
  `explain examples/skip-partial.yaml portrait-only-ui` exit 0（结论=skip、证据=-）；
  `check temp/p14-dir.yaml`（`command-exists: docs`）由 pass 转 **fail**（理由「命令不存在或不可执行：docs」）；
  `check examples/library-self-check.yaml` exit 0（5/5）、`check examples/failing-gate.yaml` exit 1、
  `coverage examples/waiver-allow.yaml` exit 0（3/3、豁免 1）、`--formt json` exit 3、
  `check examples/extended-checks.yaml --format markdown --emit-omega temp/r14-omega.jsonl` 追加 1 行；
  native 后端 `check examples/extended-checks.yaml` exit 0（3/3，`moon-on-path` 的
  `found=C:\Users\victo\.moon\bin\moon.exe` 仍为文件命中）。
- 变异对照（仓内 `temp/` 备份 → 改回旧实现 → 跑包测试 → 还原并逐字节比对）：
  `skip` 解析改回恒 false ⇒ contract 4 条红；`which_with` 改回 `path_exists` ⇒
  `which_rejects_directory_candidate` 红（`"docs" != ""`）；`run_all_skipping` 改回全跑 ⇒
  `run_all_skipping_does_not_execute` 红（`2 != 1`）。三个源文件还原后 SHA256 均与备份一致。
## v0.1.12 — 2026-12-19（自主迭代第十三轮：compare 非标量 fail-closed + JUnit 控制字符 + 证据 id 绑定）

### 新增

- **`compare` 给非标量即解析失败（BUG-33）**：`metric` 判据的 `compare` 此前在
  `scalar_text` 返回 `None` 时落回缺省 `gte`——`compare: {gte: true}` 解析成功，判定照着
  用户没写的方向跑，报告无痕（实测 `check temp/r13-compare-map.yaml` 理由写「5 >= 100 不成立」）。
  现在只有**没写** `compare` 才是缺省，给了映射/序列即 `第 N 行：验收项 <id> 的 compare 必须是标量`。
- **JUnit 丢弃 XML 非法控制字符（BUG-34）**：`xml_escape` 对 < 0x20 且非 `\t/\n/\r` 的字符
  一律丢弃——XML 1.0 连 `&#27;` 都不允许。此前 `json-path` 的实际值带 ANSI ESC(0x1B)/NUL 时
  整份 JUnit 不可解析（实测 `XmlDocument`：「0x1B 是无效的字符」）。同时给 `testsuite`
  补上与 `testsuites` 一致的 `skipped`（= skip + waived）计数。
- **证据 id 绑定校验（BUG-35）**：`EvidenceStore::verify_chain` 要求每条记录的 `id`
  以 `criterion_id + "@"` 开头。此前 `id: stray-1` 挂在 `criterion_id: c1` 上两关全过、
  链条读作闭合，而按 id 回查找不到 c1 的观察值（规格 §6.1 要求 `id = <criterion_id>@<observed>`）。

### 变更

- **测试 +6（总数 137 → 143）**：`parse_fail_non_scalar_compare` /
  `parse_metric_defaults_compare_gte` / `junit_drops_illegal_control_chars` /
  `junit_testsuite_carries_skipped_count` / `evidence_chain_rejects_misbound_id` /
  `evidence_chain_accepts_well_bound_id`。
- **文档对齐现状**：规格 §4.4 补「只有没写 compare 才是缺省」、§5 错误表补 `compare`
  非标量行与非标量说明段、§6.1 补 id 绑定段、§7 补 JUnit 控制字符口径与两层 `skipped`；
  README 当前状态改第十三轮并写实跑读数 143；`memory/bugs.md` 新增 BUG-33..35（均 FIXED，逐条带锁）。

### 验证证据（当次实跑）

- `moon check --target js --deny-warn` / `--target native --deny-warn`：0 warnings / 0 errors。
- `moon test --target js`：143/143；`--target native`：143/143（汇总行读数）。
- `moon info` → `moon fmt` → `moon fmt --check`：exit 0。
- 端到端：`check examples/library-self-check.yaml --format markdown` exit 0（5/5）；
  `check examples/failing-gate.yaml` exit 1；`coverage examples/waiver-allow.yaml` exit 0（3/3、豁免 1）；
  `explain … has-readme` exit 0（pass 带证据 id）；`check examples/extended-checks.yaml --format json`
  被 `ConvertFrom-Json` 解析（passed=3、chain=0）；`--format markdown --emit-omega temp/r13-omega.jsonl`
  追加 1 行；`check temp/r13-compare-map.yaml` exit 3（点名 compare 必须是标量）；
  `check temp/r13-ctrl.yaml --format junit` 产物被 `[xml]` 解析（message=`[31mredtail`）；
  `check examples/waiver-allow.yaml --format junit` 两层 skipped 均 1。
- 变异对照（仓内 `temp/` 备份 → 改回旧实现 → 跑测试 → 还原并逐字节比对）：
  compare 分支改回 `Gte` ⇒ `parse_fail_non_scalar_compare` 红；`xml_escape` 改回原样拼接 ⇒
  `junit_drops_illegal_control_chars` 红；删掉 id 前缀分支 ⇒ `evidence_chain_rejects_misbound_id` 红。

### 遗留风险

- native 的 `command` / `http` 判据仍未接线（显式 fail-closed）。
- JUnit 丢弃控制字符是**有损**的：ESC 之后的可读部分保留，但颜色/光标序列本身不可见；
  需要原始字节请用 JSON 报告（`\u00XX` 无损转义）。
- `first_number` 只认十进制/指数写法（`0x10`、千分位 `1,000` 未支持）。
- 过程事故：本轮曾用 PowerShell `Set-Content` 整文件重写 `contract/contract.mbt`，
  写出 BOM 并改变文件字节（round 8 同类教训重演）；已从 `temp/` 备份还原并**逐字节比对确认**，
  `moon check` 通过佐证还原可信。此后所有源文件改写一律走编辑器而非 shell 重定向。

## v0.1.11 — 2026-12-19（自主迭代第十二轮：非标量可选字段 fail-closed + 参数错误按格式分流）

### 新增

- **可选字段给非标量即解析失败（BUG-31）**：`contract` 包的 `opt_string` 换成
  `opt_scalar`——`owner` / `expires` / `waiver_reason` / `workdir` / `stdout_contains` /
  `artifact` / `sha256` / `matches` / `expect_field` / metric `path` / `contains` /
  `not_contains` 出现映射或序列时返回解析错误（带行号），不再静默读成空串。
  旧行为下 `sha256: [abc]` 让「哈希必须匹配」降级成「文件存在即过」，报告仍说 pass。
- **参数解析失败的错误按格式分流（BUG-32）**：新增 `cli.machine_for_args`，`main` 在
  `parse_args` 失败（缺少子命令、未知子命令、位置参数不足）时按 `--format` 决定走 stderr
  还是 stdout。此前这类错误无条件 `println`，`check --format json` 缺路径时 stdout 非空
  且不可解析，与规格 §8「运行前的错误同样分流」相反。
- **测试 +4（总数 133 → 137）**：`parse_fail_non_scalar_sha256` /
  `parse_fail_non_scalar_matches` / `parse_fail_non_scalar_owner` /
  `machine_for_args_routes_parse_errors`。

### 变更

- **文档对齐现状**：规格 §5 错误表补「可选字段给非标量」行并说明假 GREEN 风险；
  §8「运行前的错误同样分流」补明**参数解析失败**（子命令/位置参数）同样适用；
  README 当前状态改第十二轮与实跑读数 137。

### 验证证据（当次实跑）

- `moon check --target js --deny-warn` / `--target native --deny-warn`：0 warnings / 0 errors。
- `moon test --target js`：137/137；`--target native`：137/137（汇总行读数）。
- `moon info` → `moon fmt` → `moon fmt --check`：exit 0。
- 端到端：`check temp/r12-nonscalar.yaml` exit 3，点名「验收项 h 的 sha256 必须是标量」；
  `check --format json`（缺契约路径）exit 3、stdout 0 字节、错误在 stderr；
  `check --format markdown`（缺路径）错误留在 stdout；
  `check examples/library-self-check.yaml --format json` 被 `ConvertFrom-Json` 解析（pass=5、chain=0）。

### 遗留风险

- native 的 `command` / `http` 判据仍未接线（显式 fail-closed）。
- `machine_for_args` 只看 `--format`：格式未知时无法判定目标流，按人读处理（与 dispatch 同口径）。
- 非标量错误的行号指向**验收项起始行**（`id:` 所在行），不是具体字段行。

## v0.1.10 — 2026-12-19（自主迭代第十一轮：BOM 输入兼容 + CLI 入口前缀剥离 + metric 摘要上限）

### 新增

- **契约解析接受 UTF-8 BOM（BUG-28）**：`parse_contract` 入口先剥掉开头的 U+FEFF。
  Windows 记事本 / PowerShell 5.1 `-Encoding utf8` 默认写 BOM，YAML 会把第一个键读成
  `\uFEFFname`，契约报「顶层未知字段：﻿name」——指向一个看起来完全正确的字段。
- **CLI 入口只剥运行时前缀（BUG-29）**：新增 `user_args`，js 剥 `node <cli.js>`、native 剥
  `<exe>`，其余用户参数**原样**交给参数解析。此前从第一个已知子命令开始取参数，导致
  `--format markdown check c.yaml` 的旗标被静默丢弃（实际仍输出默认 JSON）、
  `chek c.yaml` 报「缺少子命令」而不是「未知子命令：chek」。

### 变更

- **metric 证据摘要截断到 200 字符（BUG-30）**：`MetricExecutor` 的 `summary` 与其他执行器
  同口径走 `head`。来源文件很大时，整段内容此前会进入 JSON / Markdown 报告。
- **文档对齐现状**：规格 §5 增「UTF-8 BOM 属于输入兼容」段；§4.4 补证据摘要 200 字符上限；
  §8 增「入口只剥运行时前缀，不按子命令截断」段。

### 测试

- 新增 4 条（总数 129 → 133）：`parse_accepts_utf8_bom` /
  `metric_summary_truncates_long_source` / `user_args_strips_runtime_prefix` /
  `user_args_keeps_flag_before_subcommand`。

### 验证证据（当次实跑）

- `moon check --target js --deny-warn` / `--target native --deny-warn`：0 warnings / 0 errors。
- `moon test --target js`：133/133；`--target native`：133/133（汇总行读数）。
- `moon info` → `moon fmt` → `moon fmt --check`：exit 0。
- 端到端：`check temp/r11-bom.yaml`（UTF-8 BOM 契约）exit 0（1/1）；
  `check --format markdown check examples/library-self-check.yaml` 实为
  `moon run cli -- --format markdown check …` exit 0 且输出 Markdown（旗标前置生效）；
  `moon run cli -- chek …` exit 3（「未知子命令：chek」）；`check temp/r11-num.yaml` exit 0
  （JSON 数值 1.0 / 1000 与 expect_value `1` / `1000` 判定通过）。

### 遗留风险

- native 的 `command` / `http` 判据仍未接线（显式 fail-closed）。
- `user_args` 以「第二个 token 以 `.js`/`.mjs` 结尾」识别 js 脚本前缀；native 首个用户参数
  恰好是 `.js` 路径的非法用法会被当成前缀剥掉（无子命令时本就无法解析）。

## v0.1.9 — 2026-12-18（自主迭代第十轮：豁免 owner + metric path 必填 + 证据 id 校验 + 数值抽取加固）

### 新增

- **豁免项必须给出 `owner`（BUG-24）**：`parse_contract` 在「expires / waiver_reason 成对」
  之后追加校验，`contract.validate` 同口径补一条。规格 §3.1 早已把 owner 写作豁免项必填，
  但实现一直放行——无主豁免到期没人销账、出事没人跟进，却仍以 `waived` 出现在报告里。
- **metric 判据 `path` 必填（BUG-25）**：`build_spec` 的 metric 分支在 threshold 之后要求
  `path`，`validate` 同步补「是 metric 判据但未给出 path」。此前缺 path 的契约能解析成功，
  跑起来只能判红 `source-empty`——可解析期的配置错误被推到执行期。
- **证据链按判定的 `evidence_id` 校验（BUG-26）**：`verify_chain` 由「同 criterion_id 下有记录」
  收紧为「判定会引用的 `<criterion_id>@<observed>` 必须存在」。此前一条历史记录就能让
  链条显示闭合，而判定引用的证据 id 根本不存在——判定与证据各说各话。
- **metric 数值抽取加固（BUG-27）**：`first_number` 先截数值字符段、再从右收缩到首个可解析前缀。
  `version 1.2.3` 取 `1.2`（旧实现报「未找到数值」）、`1e5` 取 `100000`（旧实现静默读到 `1`）。
  扫描起点也修正：`e`/`E` 只在数值已开始后才计入（否则 "version" 的首字母会把扫描带偏）。

### 变更

- **文档对齐现状**：`docs/contract-dsl-spec.md` §4 标题「四类判据」改「七类」；§4.1 的
  `workdir` 语义由「相对契约文件所在目录」改为「相对 CLI 进程当前目录」，并补一段
  相对路径统一口径（实现从未按契约目录解析，旧写法是文档漂移）；§4.4 补 `path` 必填
  与取值口径（首个可解析数值字面量）、`compare` 缺省 `gte`；§5 错误表补「豁免项缺 owner」
  与 metric 的 `path`；§6.1 证据 id 约束补「必须等于 `<criterion_id>@<observed>`」。

### 测试

- 新增 7 条（总数 122 → 129）：`parse_fail_waiver_without_owner` /
  `validate_rejects_waiver_without_owner` / `parse_fail_metric_without_path` /
  `validate_rejects_metric_without_path` / `evidence_chain_rejects_mismatched_evidence_id` /
  `first_number_stops_at_second_dot` / `first_number_returns_none_without_number`。

### 验证证据（当次实跑）

- `moon check --target js --deny-warn` / `--target native --deny-warn`：0 warnings / 0 errors。
- `moon test --target js`：129/129；`--target native`：129/129（汇总行读数）。
- `moon info` → `moon fmt` → `moon fmt --check`：exit 0。
- 端到端：`check examples/library-self-check.yaml --format markdown` exit 0（5/5）；
  `check examples/waiver-allow.yaml` exit 0（3/3、豁免 1）；
  `check temp/r10-waiver-no-owner.yaml` exit 3（「第 3 行：豁免项必须给出 owner…」）；
  `check temp/r10-metric-no-path.yaml` exit 3（「第 3 行：metric 判据必须给出 path…」）；
  `check temp/r10-metric-multidot.yaml` exit 0（源文件 `version 1.2.3`，eq 1.2 判定通过）。

### 遗留风险

- 豁免到期仍不自动判红（判定内核不读时钟，见规格 §3.2 收窄说明）。
- native 的 `command` / `http` 判据仍未接线（显式 fail-closed，不伪造阳性）。
- `first_number` 只认十进制/指数写法，`0x10`、千分位 `1,000` 这类格式仍按首个可解析前缀读。

## v0.1.8 — 2026-12-18（自主迭代第九轮：未知字段 fail-closed + 控制字符转义 + 截断加固）

### 新增

- **解析层未知字段 fail-closed（BUG-21）**：新增 `top_keys` / `criterion_keys` /
  `spec_keys` 三张已知字段表与 `unknown_keys`，`parse_contract` 在顶层、验收项、`spec`
  三处逐层校验。此前 `spec` 里的 `sha256x` 拼错会被 `sm.get("sha256")` 静默读成空串，
  「哈希必须匹配」降级成「文件存在即过」而报告仍说 pass；`expire` 拼错则让豁免静默失效。
  现在一律退出码 3 并点名「第 N 行：…有未知字段：sha256x」。

### 变更

- **JSON 控制字符全量转义（BUG-22）**：`report` 与 `evidence` 的 `json_escape` 在
  `\b`/`\f` 之外，把其余 < 0x20 字符统一编码成 `\u00XX`（新增 `hex_digit` /
  `unicode_escape`）。命令 stdout 里的 ANSI ESC（0x1B）此前会被原样写进 JSON，
  整份报告/证据当场变成非法文档；证据只写不删，坏一次就回读不回来。
- **证据摘要按字符截断（BUG-23）**：`exec.head` 不再用 `String::exact_view`——它在
  切点落在 UTF-16 代理对中间时 panic（命令输出带 emoji 且超过 200 单元即触发）。
  改为按字符逐个累积，取满 n 个字符即停。

### 测试

- 新增 6 条（总数 116 → 122）：`parse_fail_unknown_spec_field` /
  `parse_fail_unknown_criterion_field` / `parse_fail_unknown_top_level_field` /
  `json_escapes_control_chars` / `evidence_roundtrip_control_chars` /
  `command_summary_truncates_emoji_safely`。
- `parse_fail_command_exists_without_program` 的输入由「`spec.path: moon`（错误字段）」
  改为「`spec: {}`」——原输入现在会先命中未知字段校验，改后仍锁「缺 program」这条路径。

### 验证证据（当次实跑）

- `moon check --target js --deny-warn`：0 warnings / 0 errors。
- `moon test --target js`：122/122；`--target native`：122/122（汇总行读数）。
- `moon info` → `moon fmt` → `moon fmt --check`：exit 0。
- 端到端 `check temp/r9-unknown.yaml`（`spec.sha256x` 拼错）⇒ exit 3，
  stderr「第 9 行：验收项 c1 的 spec 有未知字段：sha256x」，stdout 零字节。

### 遗留风险

- 未知字段校验只覆盖解析层；手工构造的 `Contract` 结构里没有「多余字段」这个概念，
  因此 `contract.validate` 不重复这条判据（它校验的是结构不变量）。
- `head` 的 n 仍以「字符」计，而 `s.length()` 是 UTF-16 单元数——长度预判与截断口径
  不完全一致（只影响是否走截断分支，不会切坏字符）。

## v0.1.7 — 2026-12-18（自主迭代第八轮：CLI 参数位置无关 + 双后端命令解析同源）

### 新增

- **位置参数抽取单一实现（BUG-16）**：新增 `cli.positionals`，`parse_args` 与
  `count_positionals` 都改走它，两处口径不会再漂移。**旗标与位置参数位置无关**：
  `check --format markdown c.yaml` 与 `check c.yaml --format markdown` 解析成同一条命令。
  此前按 `args[1]` 取路径，旗标前置时报「契约文件不存在：--format」——参数没错、命令却跑不了。
- **重复旗标 fail-closed（BUG-17）**：`validate_flags` 统计出现次数，同一旗标出现两次
  （`--format json --format markdown`）⇒ 退出码 3 并点名「重复旗标」。此前只有第一个生效，
  用户看到的格式与参数表不一致。
- **运行前错误按格式分流（BUG-18）**：新增 `cli.error_goes_to_stderr`；`dispatch` 先确定
  目标格式，参数非法 / 契约读不到 / 契约校验不通过 / 证据写入失败在机器可读格式下写 stderr，
  stdout 保持零字节。`contract_ok` 增加 `machine` 形参，违规清单同样分流。
- **`command-exists` 双后端同源（R14 部分收口，BUG-19）**：新增 `which_candidates`
  （纯函数，PATH 文本 → 候选路径）与 `which_with_path` / `which_from_env`（共享探测）。
  Windows 依次尝试原样名与 `.exe` / `.cmd` / `.bat` / `.com`；空 PATH 段跳过。
  native 后端不再一律返回「找不到」，js 后端也不再 spawn `where` / `which`（少一个进程、
  少一个外部依赖，规则只剩一份）。

### 变更

- **Markdown 表格转义（BUG-20）**：新增 `report.md_cell_escape`，`to_markdown` 的
  id / 理由 / 证据 id 一律转义——`|` 写成 `\|`、换行写成 `<br>`、回车丢弃。此前理由里
  带一个竖线就把表格切成多列，带换行就把表格行拦腰截断。测试锁「每条验收项恰好占一行」。
- **JSON 转义补全（BUG-20 同族）**：`report` 与 `evidence` 的 `json_escape` 增加
  `\b` / `\f`——它们是 < 0x20 控制字符，原样写出同样是非法 JSON。
- 测试新增 9 条（总数 107 → 116）：`parse_args_flag_before_positional`、
  `positionals_keeps_order_and_skips_flags`、`validate_flags_rejects_duplicate`、
  `error_goes_to_stderr_follows_machine_format`、`markdown_escapes_table_cells`、
  `which_candidates_*` ×4（`exec/runtime_wbtest.mbt` 白盒，双后端同源）。

### 验证证据（当次实跑）

- `moon check --target js --deny-warn` / `--target native --deny-warn`：0 warnings / 0 errors。
- `moon test --target js`：116/116；`--target native`：116/116（汇总行读数）。
- `moon info` → `moon fmt` → `moon fmt --check`：exit 0。
- 端到端：`check --format markdown examples/library-self-check.yaml` exit 0（旗标前置）；
  `check … --format json --format junit` exit 3（重复旗标）；
  `check --format json missing-contract.yaml` exit 3 且 stdout 零字节；
  `check temp/r8-pipe.yaml --format markdown` 输出 `a\|b`（表格未被拆坏）；
  `--format json` 产物被 `json.load` 解析（pass=5/5、`chain_problems=[]`）；
  `--format junit` 产物被 XML 解析器解析（failures=1）；
  `moon run cli --target native -- check examples/extended-checks.yaml` exit 0，
  `moon-on-path` pass（`found=C:\Users\victo\.moon\bin\moon.exe`），此前 native 恒 fail。

### 遗留风险

- native 的 `command` / `http` 判据仍未接线（显式 fail-closed，不伪造阳性）。
- 双后端 PATH 探测只覆盖 `PATH`/`PATHEXT` 标准集合；非标准扩展名（自定义 `PATHEXT`）不认。

## v0.1.6 — 2026-12-17（自主迭代第七轮：机器可读面自洽 + Omega 落盘 fail-closed）

### 新增

- **字符串转义（BUG-14）**：`report.to_json` 的 `contract` / `id` / `reason` / `evidence_id`
  一律走 `json_escape`；`to_junit_xml` 的 `name` / `classname` / `message` 一律走新增的
  `xml_escape`。此前理由里只要出现一个引号（如 json-path 的 `expect_value` 写成 `a"b`），
  产出的就是半截文档——`json.loads` / XML 解析器当场失败，CI 读不到任何判定结论。
- **断链明细进 JSON 报告（R16 收口）**：新增 `report.to_json_with_chain`，顶层多一个
  `chain_problems[]` 字段（空数组＝链条闭合）。链断时退出码仍为 4，但机器侧不必再靠
  stderr 拼凑原因。`to_json` 等价于「无断链」。
- **Omega 落盘 fail-closed（BUG-15）**：新增 `omega_may_use_stdout` / `validate_omega_stdout`。
  `--format json|junit|xml`（json 是默认格式）下 `--emit-omega` 必须给出输出路径，否则退出码 3。
  该校验在**跑契约之前**执行，且错误信息同样走 stderr——失败时 stdout 零字节，不会自己把
  重定向结果弄脏。

### 变更

- **CLI 先算断链后渲染**：`chain = store.verify_chain(...)` 提到渲染之前，JSON 渲染带明细；
  `render_chosen` 增加 `chain_problems` 形参。
- 测试新增 5 条：JSON 转义（引号/反斜杠/换行）、`chain_problems` 有无两态、JUnit 属性转义、
  Omega stdout 格式判定、`validate_omega_stdout` 四条分支（正/负向）。
- `docs/contract-dsl-spec.md` §7 增「字符串转义」与「`chain_problems`」段，§8 增
  「`--emit-omega` 与输出分流互斥」段；README 当前状态改第七轮。

### 验证证据（当次实跑）

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 类型检查（js） | `moon check --target js --deny-warn` | exit 0（0 warnings / 0 errors） |
| 类型检查（native） | `moon check --target native --deny-warn` | exit 0（0 warnings / 0 errors） |
| 单元测试（js） | `moon test --target js` | Total tests: 107, passed: 107, failed: 0 |
| 单元测试（native） | `moon test --target native` | Total tests: 107, passed: 107, failed: 0 |
| 格式化 | `moon info` → `moon fmt` → `moon fmt --check` | exit 0，无格式差异 |
| JSON 带断链字段 | `check examples/library-self-check.yaml --format json` | exit 0，`chain_problems=[]`，`json.load` 通过 |
| 引号转义（JSON） | `check temp/r7-quote.yaml --format json`（期望值 `a"b`） | exit 0，`json.load` 通过，reason 原样含 `a"b` |
| 引号转义（XML） | 同上 `--format junit` | exit 0，`ElementTree.parse` 通过 failures=1 |
| Omega 缺路径被拒 | `check examples/library-self-check.yaml --emit-omega` | exit 3，stdout 0 字节，错误在 stderr |
| Omega 人读放行 | `check examples/extended-checks.yaml --format markdown --emit-omega` | exit 0，语料在 stdout |
| 元计划 schema | `python scripts/check_meta_goals.py` | 通过（1 个目标、acceptance 10 条） |

### 遗留风险

| # | 风险 | 处置 |
| --- | --- | --- |
| R13 | 立项卡 / 申报书 / 申报前自查三份材料不在本仓 | 需要时向负责人索取 |
| R14 | `native` 后端 `command` / `command-exists` / `http` 仍未接线 | 显式 fail-closed；需要时用 js 后端 |
| R15 | `moon publish` 未做 | 发布链路下一阶段 |

## v0.1.5 — 2026-12-17（自主迭代第六轮：机器可读输出分流 + 位置参数 fail-closed + 校验口径统一）

### 新增

- **输出分流（BUG-9）**：新增 `is_machine_format` / `emit_human`。`check --format json|junit|xml`
  时，证据条数行、覆盖率明细、证据链断链报告、Omega 落盘提示一律写 **stderr**，stdout 只剩
  报告正文——`check … --format junit > report.xml` 从此得到合法 XML（此前尾部多两段人读文本）。
  `markdown` / `md` 仍全程 stdout。
- **位置参数 fail-closed（BUG-10）**：新增 `count_positionals` / `validate_positionals`。
  `check a.yaml b.yaml` 不再只跑第一份并静默丢弃第二份，而是退出码 3 点名期望/实际个数；
  旗标取值与 `--emit-omega` 的可选输出路径不计入位置参数。
- **证据载入不变量（BUG-13）**：`EvidenceStore::from_json` 改走 `append_unique`，重复 id 直接
  报错。此前用低层 `append` 会保留两条，`get` 只命中第一条——等于用新证据覆盖旧证据。
- 测试新增 7 条：位置参数计数/校验（正向+负向）、机器格式判定、`from_json` 重复 id、
  `validate` 豁免成对（正向+负向）；`markdown_coverage_detail` 增「小节只出现一次」断言。

### 变更

- **Markdown 覆盖率不再重复（BUG-11）**：`report.to_markdown` 正文已有 `## 覆盖率` 表，
  CLI 不再追加同形状小节；机器格式下该明细走 stderr。
- **`contract.validate` 补豁免成对校验（BUG-12）**：解析层拦「`expires` 与 `waiver_reason`
  只给其一」，`validate` 此前不拦——手工构造的 `Contract` 可绕过。现两层同口径。
- `docs/contract-dsl-spec.md`：§5 增「第二道门 contract.validate」、§6.1 增「载入路径同口径」、
  §7 增「不重复追加」、§8 增「位置参数恰好匹配」与「输出分流（机器可读格式）」。
- `README.md`：当前状态改第六轮；能力全景新增「机器可读输出」一行。

### 验证证据（当次实跑）

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 类型检查 + 零警告（js） | `moon check --target js --deny-warn` | exit 0（0 warnings / 0 errors） |
| 类型检查 + 零警告（native） | `moon check --target native --deny-warn` | exit 0（0 warnings / 0 errors） |
| 单元测试（js） | `moon test --target js` | Total tests: 102, passed: 102, failed: 0 |
| 单元测试（native） | `moon test --target native` | Total tests: 102, passed: 102, failed: 0 |
| 格式化 | `moon info` → `moon fmt` → `moon fmt --check` | exit 0，无格式差异 |
| junit stdout 纯净 | `check examples/library-self-check.yaml --format junit > temp/r6-junit.xml` | exit 0，XML 解析通过 tests=5 |
| json stdout 纯净 | 同上 `--format json` | exit 0，JSON 解析通过 pass=5/5 |
| markdown 不重复 | 同上 `--format markdown` | exit 0，`## 覆盖率` 小节计数 = 1 |
| 失败门禁 | `check examples/failing-gate.yaml --format json` | exit 1（has_blocker=true） |
| 多余位置参数 | `check examples/library-self-check.yaml extra.yaml` | exit 3，点名「多余的位置参数：期望 1 个，实际 2 个」 |
| 端到端（覆盖率/解释） | `coverage examples/waiver-allow.yaml` / `explain … has-readme` | exit 0（3/3 豁免 1）/ exit 0（pass 带证据 id） |
| 端到端（Omega 追加） | `check examples/extended-checks.yaml --format markdown --emit-omega temp/r6-omega.jsonl` | exit 0，语料 1 行 |
| 元计划 schema | `python scripts/check_meta_goals.py` | 通过：1 个目标，acceptance 10 条 |

### 遗留风险

| # | 风险 | 处置 |
| --- | --- | --- |
| R13 | 立项卡 / 申报书 / 申报前自查三份材料不在本仓 | 需要时向负责人索取 |
| R14 | `native` 后端 `command` / `command-exists` / `http` 仍未接线 | 显式 fail-closed；需要时用 js 后端 |
| R16 | 证据链断链问题只体现在 stderr 与退出码 4，未进 JSON 报告字段 | 机器侧只能看退出码；下一步把 `chain_problems` 并入报告 |

## v0.1.4 — 2026-12-17（自主迭代第五轮：警告清零 + 旗标按子命令 fail-closed + 文档回到现状）

### 新增

- **警告清零（CI `--deny-warn` 从此可通过）**：上一轮 `moon check` 有 77 条警告，
  而 `.github/workflows/stable_check.yml` 跑的是 `moon check --deny-warn`——
  也就是说 CI 实际上一直是红的。本轮逐类清掉：测试里的隐式包引用改为 `@exec.`
  限定（66 条）、弃用 API 换成新写法（`to_string` → `to_owned`、
  `trim_space` → `trim`、`is_some()` → `is Some(_)`、`view` → `exact_view`，9 条）、
  歧义空字面量 `{}` 改为显式 `Map([])`（2 条）。
- **`cli` 测试转白盒**：`cli/cli_test.mbt` → `cli/cli_wbtest.mbt`，
  `moon.pkg` 的 `for "test"` 改为 `for "wbtest"`。消除工具链对「main 包只有黑盒测试」
  的预警（该形态未来版本会停止生成黑盒测试）。
- **旗标按子命令收紧**：新增 `allowed_flags` / `validate_flags_for`——`--format` /
  `--emit-omega` 只对 `check` 有效；给 `explain` / `coverage` 传任何 `--` 旗标
  ⇒ 退出码 3 且点名「该子命令不接受旗标」。此前是静默忽略。
- **`explain` / `coverage` 补契约结构校验**：抽出 `contract_ok`，三个子命令同口径——
  契约违规时打印全部问题并以退出码 3 结束，不再出现「`check` 判红、`coverage` 照旧出数」。

### 变更

- `README.md`：快速上手改为可直接跑通的实跑命令；能力全景表按现状打勾；
  工具链版本对齐 `toolchain.json`（0.1.20261207）；删除指向仓内不存在文件的三处文档链接。
- `docs/contract-dsl-spec.md` §8：新增「旗标按子命令划分」表与「契约校验三命令一致」段；
  文末不再引用仓内不存在的立项卡。
- `plans/meta/moon-acceptance-delivery-gate.yaml`：notes 里的 dangling 文档路径改指
  `docs/contract-dsl-spec.md` §9 与 AGENTS.md「范围纪律」。

### 验证证据（当次实跑）

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 类型检查 + 零警告 | `moon check --deny-warn` | exit 0（148 tasks，0 warnings，0 errors） |
| 单元测试（js） | `moon test --target js` | Total tests: 95, passed: 95, failed: 0 |
| 单元测试（native） | `moon test --target native` | Total tests: 95, passed: 95, failed: 0 |
| 格式化 | `moon info` → `moon fmt` → `moon fmt --check` | exit 0，无格式差异 |
| 端到端（正常） | `moon run cli --target js -- check examples/library-self-check.yaml --format markdown` | exit 0，判定 5/5，豁免 0 |
| 端到端（失败门禁） | 同上 `check examples/failing-gate.yaml` | exit 1（有 blocker） |
| 端到端（覆盖率） | 同上 `coverage examples/failing-gate.yaml` | exit 0，判定 2/2 |
| 端到端（解释） | 同上 `explain examples/library-self-check.yaml has-readme` | exit 0，结论=pass 且带证据 id |
| 端到端（旗标越界） | 同上 `explain … --format json` | exit 3，点名「该子命令不接受旗标：--format」 |
| 端到端（Omega 追加） | 同上 `check examples/extended-checks.yaml --emit-omega temp/omega-corpus.jsonl` | exit 0，语料已追加 |
| 元计划 schema | `python scripts/check_meta_goals.py` | 通过：1 个目标，acceptance 10 条 |

### 遗留风险

| # | 风险 | 处置 |
| --- | --- | --- |
| R13 | 立项卡 / 申报书 / 申报前自查三份材料不在本仓（BUG-7 只修了指向，没补文件） | 需要时向负责人索取；补入前 README 不再声称它们在本仓 |
| R14 | `native` 后端 `command` / `command-exists` / `http` 仍未接线（沿 R10） | 显式 fail-closed；需要时用 js 后端 |

## v0.1.3 — 2026-12-17（自主迭代第四轮：证据链门禁 + CLI 参数 fail-closed）

### 新增

- **证据链接进 `check` 主流程**：输出报告与覆盖率明细后调用 `EvidenceStore::verify_chain`；
  断链逐条点名并以**退出码 4** 结束，且不产出 Omega 语料（链断则任何 pass 不成立）。
- **CLI 参数 fail-closed**：`--format` 缺值 / 未知值（非 `json`/`markdown`/`md`/`junit`/`xml`）
  ⇒ 退出码 3；任何未知 `--` 旗标 ⇒ 退出码 3（不再静默回落 JSON、不再忽略拼错旗标）。
- **写证据改用 `append_unique`**：重复证据 id 报错且不落库，与只写不删口径一致。
- 新增 5 条 CLI 测试：格式解析正向/未知/缺值、未知旗标、断链报告形状。

### 验证证据

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 类型检查（js） | `moon check --target js` | 0 errors |
| 单元测试（js） | `moon test --target js` | Total tests: 93, passed: 93, failed: 0 |
| 单元测试（native） | `moon test --target native` | Total tests: 93, passed: 93, failed: 0 |
| 端到端（正常） | `moon run cli --target js -- check examples/library-self-check.yaml --format markdown` | 退出码 0，5/5 判定、豁免 0 |
| 端到端（豁免） | `moon run cli --target js -- check examples/waiver-allow.yaml` | 退出码 0，判定 3/3、豁免 1 |
| 端到端（未知格式） | 同上 `--format yaml` | 退出码 3，点名未知格式 |
| 端到端（拼错旗标） | 同上 `--formt json` | 退出码 3，点名未知旗标 |

### 遗留风险

| # | 风险 | 处置 |
| --- | --- | --- |
| R9 | 旧版证据 JSON 缺 `contract_name`，反序列化会失败 | 本仓无持久化库；跨版本读取需显式迁移 |
| R10 | native 后端 `command-exists` / `command` / `http` 仍未接线（沿用 R7） | 显式 fail-closed，需要时用 js 后端 |
| R11 | `cli` 为 main 包，黑盒测试触发工具链警告 | 行为已锁；后续可迁到独立包消警告 |
| R12 | 证据链门禁只在 `check` 接线，`explain` / `coverage` 不校验链 | 只读展示命令；需要门禁时用 `check` |

## v0.1.2 — 2026-12-17（自主迭代第三轮：判定内核硬化 + 证据链完整性 + CLI 覆盖率报告）

### 新增

- **判定内核/解析边界硬化**：`name` 为空即解析失败；`validate` 与解析层口径对齐
  （空契约、空名、全部判据的必填参数、file-content 内容断言），一次报清全部违规。
  新增正负向测试：空契约（缺 criteria / criteria: [] / 空 name）、重复项（重复 id 拒绝 /
  不同 id 放行）、非法判据类型（kind 非标量、spec 非映射、threshold 非数值、顶层非映射）。
- **证据溯源链**：`Evidence` 新增 `contract_name`；新增 `EvidenceTrace`
  （契约名 → 验收项 → 判据 → 证据 id）与 `EvidenceTrace::to_json`；新增
  `EvidenceStore::append_unique`（重复 id 拒绝且不落库）与
  `EvidenceStore::verify_chain`（断链一次报清）。JSON 序列化往返携带契约名，
  缺 `contract_name` 反序列化即报错（fail-closed）。
- **CLI 覆盖率报告**：`check` 在判定报告后输出 Markdown 覆盖率明细
  （判定数 / 总数 / 豁免数）；`coverage` 单行文本与 JSON/Markdown/Omega 报告的
  `coverage` 同步带出 `waived`。`Coverage` 结构新增 `waived` 字段。
- **文档**：`docs/contract-dsl-spec.md` 新增 §6.1 证据溯源链、§6.2 覆盖率口径、
  §7 覆盖率报告形状；README 当前状态更新为第三轮。

### 验证证据

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 类型检查（js） | `moon check --target js` | 0 errors |
| 单元测试（js） | `moon test --target js` | Total tests: 88, passed: 88, failed: 0 |
| 单元测试（native） | `moon test --target native` | Total tests: 88, passed: 88, failed: 0 |
| 格式化 | `moon fmt` → `moon info && moon fmt` | 完成，无错误 |
| 端到端（覆盖率明细） | `moon run cli --target js -- check examples/library-self-check.yaml` | 5/5 判定、豁免 0，输出三行 Markdown 覆盖率表 |
| 端到端（豁免计数） | `moon run cli --target js -- check examples/waiver-allow.yaml` | 判定 3 / 总数 3 / 豁免 1 |

### 遗留风险

| # | 风险 | 处置 |
| --- | --- | --- |
| R9 | 旧版证据 JSON 无 `contract_name`，反序列化会失败 | 版本内数据均为本轮生成；跨版本读取需显式迁移（本仓无持久化库） |
| R10 | native 后端 `command-exists` / `command` / `http` 仍未接线（沿用 R7） | 显式 fail-closed，需要时用 js 后端 |
| R11 | `cli` 为 main 包，黑盒测试触发工具链警告 | 行为已锁；后续可迁到独立包消警告 |

## v0.1.1 — 2026-12-16（自主迭代第二轮）

### 新增

- **三类新判据**：`file-content`（contains / not_contains）、`command-exists`（program）、
  `json-path`（path + json_path + expect_value）。`CriterionKind` / `CriterionSpec` /
  解析层 / 执行器 / 证据序列化的 kind 表已同步扩展，编译器穷尽匹配把关。
- **`command-exists` 的 IO 端口**：`Io` 新增 `which_fn`；js 后端经 `where` / `which` 解析，
  native 后端未接线时返回空串并判红（不伪造阳性）。
- **`--emit-omega`**：`check` 可输出 `omega-corpus/v0.1` 语料；每条 assertion 带
  `trace`（契约名 / 验收项 id / 证据 id），顶层带 `generated_from`；给路径时**追加写**
  （只写不删），不给路径输出 stdout。见 `docs/competition/omega-integration-mapping.md` §3.1。
- **示例契约** `examples/extended-checks.yaml` 与 `examples/metrics/report.json`。
- **文档**：`docs/contract-dsl-spec.md` 增 §4.5–4.7 与解析失败 / CLI 口径；
  README 的判据数与当前状态同步。

### 验证证据

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 类型检查（js） | `moon check --target js` | 0 errors |
| 类型检查（native） | `moon check --target native` | 0 errors |
| 单元测试（js） | `moon test --target js` | Total tests: 55, passed: 55, failed: 0 |
| 单元测试（native） | `moon test --target native` | Total tests: 55, passed: 55, failed: 0 |
| 格式化 | `moon info && moon fmt` | 完成，无格式差异 |
| 端到端 | `moon run cli --target js -- check examples/extended-checks.yaml --emit-omega <path>` | 3/3 pass；连续两次输出后目标文件 2 行（追加不覆盖） |

### 遗留风险

| # | 风险 | 处置 |
| --- | --- | --- |
| R7 | native 后端 `command-exists` / `command` / `http` 未接线 | 显式 fail-closed；需要时用 js 后端 |
| R8 | Omega 语料消费方（fist-mbt 侧步骤 1/2）尚未落地 | 本仓已交付步骤 3，schema 待对端确认 |

## v0.1.0 — 2026-12-11（立项期）

### 新增

- **仓骨架**：MoonBit 模块 `vicTop-cw/moon-acceptance`（Apache-2.0），包分层
  `core` / `contract` / `evidence` / `exec` / `report` / `cli`，双后端 `js+native`。
- **判定内核**（`core/acceptance_core.mbt`）：纯函数 `judge(contract, results, waivers, skipped)
  → RunResult`。类型契约含 `Criterion` / `CriterionSpec` / `CriterionResult` / `Verdict` /
  `VerdictStatus` / `Severity` / `CriterionKind` / `CompareOp` / `Summary` / `Coverage` / `RunResult`。
  零 IO、零网络、零全局态；core 包零第三方依赖。
- **判定规则**：判据满足且有证据 ⇒ `pass`；满足但缺证据 ⇒ `fail`；不满足 ⇒ `fail`；
  未产生执行结果 ⇒ `fail`；豁免 ⇒ `waived`；显式跳过 ⇒ `skip`；
  存在 blocker 级失败 ⇒ `has_blocker = true`。
- **执行器 trait**（`exec/executor.mbt`）：`Executor` trait，判据 → 证据（不是结论）。
- **证据模型**（`evidence/evidence.mbt`）：`Evidence` / `EvidenceStore`，只追加、不提供删除接口。
- **报告层**（`report/report.mbt`）：`to_json` / `to_markdown` / `to_junit_xml`，
  三者渲染同一份 `RunResult`，不重复计算判定。
- **契约解析骨架**（`contract/contract.mbt`）：`parse_kind` / `parse_severity` / `parse_compare`
  未知值即报错（不静默降级）；`validate` 返回**全部**结构违规项而非首个。
- **契约 DSL 规格**（`docs/contract-dsl-spec.md`）：字段表、四类判据 spec 形状、
  fail-closed 错误口径（含行号要求）、判定规则表、CLI 契约与退出码、明确不做清单。
- **元计划目标**（`plans/meta/moon-acceptance-delivery-gate.yaml`）：10 条可判定 acceptance。
- **元计划校验器**（`scripts/check_meta_goals.py`）：借用 fist-mbt 的 `load_meta()` 实现校验，
  **不建第二份解析器**。

### 验证证据

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 类型检查（js） | `moon check --target js` | 0 errors |
| 类型检查（native） | `moon check --target native` | 0 errors |
| 单元测试（js） | `moon test --target js` | Total tests: 10, passed: 10, failed: 0 |
| 单元测试（native） | `moon test --target native` | Total tests: 10, passed: 10, failed: 0 |
| 弃用警告 | `moon test --target js` / `--target native` | deprecated 计数 0 |
| 元计划 schema | `python scripts/check_meta_goals.py` | 通过：共 1 个目标，active 1 个，acceptance 10 条 |

**测试覆盖的判定分支**（每条规则有正有负，负向能红才算锁）：
`judge_pass_with_evidence` / `judge_fail_when_evidence_missing` / `judge_fail_when_no_result` /
`judge_fail_carries_reason` / `judge_skip` / `judge_waived` / `judge_blocker_sets_flag` /
`judge_non_blocker_does_not_set_flag` / `judge_is_deterministic` / `judge_coverage`。

### 遗留风险

| # | 风险 | 影响 | 处置 |
| --- | --- | --- | --- |
| R1 | DSL 文本解析层未实现（只到类型与校验口径） | 契约文件还不能真正加载 | W1 完成；解析失败必须带行号（规格 §5） |
| R2 | 四类执行器未实现 | 判定内核只能靠构造 `CriterionResult` 驱动 | W2 完成；`http` 执行器**必须用本地回环**，不依赖外网 |
| R3 | 「到期豁免自动判红」依赖日期注入，判定内核不读时钟 | 与立项卡场景二的表述有落差 | **本周内定**：不交付则同步改申报书第 5 项（规格 §3.2 已标注） |
| R4 | CLI 未接线 | README 的命令是接口形态说明，非可跑命令 | W3 完成，届时回填 README 实跑读数 |
| R5 | 示例、CI、`moon publish` 未做 | 验收九条尚未满足 | W3-W4 完成 |
| R6 | 饱和度模块若被误写进核心功能表 | 构成「承诺未交付」，触发章程第六章限制 | 已在 AGENTS.md 立「范围纪律」硬约束 + 元计划 notes 双写 |

### 已知边界

- 判定内核不读时钟、不取随机数、不做 IO——这是「判定结果逐字节可复现」的实现基础。
- 不做证据签名 / Merkle 根 / 审计哈希链（该层已有项目覆盖）。
- 契约只支持声明式，无脚本字段。
- YAML 走 `moonbit-community/yaml` 的子集，不支持锚点、多文档。

---

*本文按版本追加记录当时事实，不做追改。*
