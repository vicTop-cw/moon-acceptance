# 缺陷账本

> 发现即入账。状态段用 `### FIXED` / `### NOT-FIXED` 标注。
> 修好了写 FIXED 并注明验证方式；没修写 NOT-FIXED 并注明阻塞原因。

## BUG-1 [2026-12-11] core 包 moon.pkg 自引用导致 import 环

- **现象**：`moon check` 报 `Import loop detected: moon-acceptance -> report -> core -> core`。
- **原因**：`core/moon.pkg` 里写了 `import { "vicTop-cw/moon-acceptance/core" }`，包导入自己。
- **处置**：删除 core 的自引用 import。根 `moon.pkg` 同样不得导入自己的子包。
- **验证**：`moon check --target js` / `--target native` 均 0 errors。

### FIXED

修复于 2026-12-11。双后端 `moon check` 通过。

## BUG-2 [2026-12-11] 跨包构造枚举与结构体报 "Cannot create values of the read-only type"

- **现象**：`contract` 包里 `@core.CriterionKind::Command` 报只读类型不可构造；
  测试里 `@core.Contract::{...}` 同样报错。
- **原因**：MoonBit 中 `pub enum` / `pub struct` 的**变体与字段默认只读**，
  跨包构造需要显式放开可见性。
- **处置**：core 包所有跨包使用的枚举与结构体改用 `pub(all) enum` / `pub(all) struct`；
  `evidence` 与 `contract` 包同样处理。
- **验证**：`moon check` 双后端 0 errors；测试 10/10 通过。

### FIXED

修复于 2026-12-11。依据：`moonbit-community/yaml` 源码中 `pub(all) enum Yaml` 的写法。

## BUG-3 [2026-12-11] 断言宏语法用错

- **现象**：`assert_eq!(a, b)` 解析失败，报 `unexpected f!(..), you may expect f(..)`。
- **原因**：MoonBit 的断言是 `assert_eq(a, b)`，**不带感叹号**。
- **处置**：全部改为无感叹号形式。
- **验证**：`moon test --target js` 10/10 通过。

### FIXED

修复于 2026-12-11。依据：`moonbit-community/yaml` 的 `loader_test.mbt` 断言写法。

## BUG-4 [2026-12-11] `Set::new()` 已弃用

- **现象**：`moon test` 报 `Warning (deprecated): Use Set([], capacity=...) instead`。
- **处置**：测试中改用 `Set::new(capacity=0)`。
- **验证**：js / native 双后端 deprecated 计数均为 0。

### FIXED

修复于 2026-12-11。

## BUG-5 [2026-12-11] `moon add` 依赖下载报「拒绝访问」

- **现象**：`moon check` 报 `Failed to resolve the module dependency graph` +
  `拒绝访问。 (os error 5)`，发生在把 `moonbit-community/yaml` 解压进仓内 `.mooncakes/` 缓存时。
- **原因**：首次解压时目录权限状态导致写入被拒；zip 本身已在
  `~/.moon/registry/cache/` 中下载成功。
- **处置**：重跑命令即完成解压（`.mooncakes/moonbit-community/yaml` 已就位），
  随后 `moon check` 正常。
- **验证**：`moon check --target js` 正常输出。

### FIXED

自行恢复于 2026-12-11。**根因未完全查清**——首次解压的权限拒绝条件不明，
若在别的机器复现需重查。留作观察项。

## BUG-6 [2026-12-17] 证据 append 允许重复 id，新证据经 get 不可达

- **现象**：`EvidenceStore::append` 不校验 id 唯一性。追加一条与既有证据同 id 的记录后，
  集合里出现两条，但 `get(id)` 恒返回第一条——新证据**写进去了却查不到**，
  等于用「只写不删」的名义做了「静默不可达」。
- **原因**：接口只承诺追加，未把「id 唯一」当不变量；证据链依赖 id 反查。
- **处置**：新增 `EvidenceStore::append_unique`（重复 id 返回错误且不落库），
  并在 `memory/bugs.md` 与 `docs/contract-dsl-spec.md` §6.1 写明 id 唯一约束。
  `append` 保留为低层接口并注明不校验唯一性。
- **验证**：`evidence/evidence_test.mbt` 的 `evidence_append_unique_rejects_duplicate`
  锁定「拒绝重复 + count 不变 + 既有记录不被覆盖」。

### FIXED

修复于 2026-12-17。验证命令：`moon test --target js`（88/88 通过）。

## BUG-7 [2026-12-17] 文档指向仓内不存在的文件 + 能力表与实现脱节

- **现象**：`README.md` 把 `docs/competition/项目立项卡_2027-01.md`、`项目申报书_2027-01.md`、
  `申报前自查_2027-01.md` 三份文件列为仓内文档，但 `docs/competition/` 下只有
  `omega-integration-mapping.md`；`plans/meta/*.yaml` 与 `docs/contract-dsl-spec.md` 文末
  也各自引用了其中一份。同时 README 的「能力全景」仍把已完成的解析层/执行器/证据模型
  标成「进行中 / 未开始」，工具链版本写着 `0.1.20261126`（`toolchain.json` 已是 `.20261207`）。
- **原因**：四轮迭代只改实现与前一轮的「当前状态」段，未回头对齐能力表、环境行与文档索引。
- **处置**：README 能力表按现状打勾、工具链对齐 `toolchain.json`、快速上手改为实跑命令、
  删除三处 dangling 链接并在同处注明材料不在本仓；`contract-dsl-spec.md` §8 与文末、
  `plans/meta/moon-acceptance-delivery-gate.yaml` notes 的引用改指仓内真实路径。
- **验证**：全仓 `Select-String` 检索 `项目立项卡|申报书|申报前自查`（排除 `_build` /
  `.mooncakes` / `memory` / `reports` 历史记录）后仅剩「说明其不在本仓」的表述；
  `python scripts/check_meta_goals.py` 通过（1 个目标，acceptance 10 条）。

### FIXED

修复于 2026-12-17（第五轮）。遗留：三份材料本身仍未补入本仓（见 CHANGELOG v0.1.4 R13），
补入前 README 不再声称它们存在。

## BUG-8 [2026-12-17] CI 跑 `moon check --deny-warn`，但本仓有 77 条警告

- **现象**：`.github/workflows/stable_check.yml` 的 check 步骤是 `moon check --deny-warn`，
  而本地 `moon check` 报 77 条警告（js 后端）/ 74 条（native）——CI 的 check 门实际一直会红。
  警告构成：测试里隐式包引用 66 条、弃用 API 9 条、歧义空字面量 2 条，
  另有「main 包只有黑盒测试」结构预警 1 条。
- **原因**：迭代中只关心 0 errors，没把「警告也是门」当验收项。
- **处置**：测试符号加 `@exec.` 限定；`to_string`→`to_owned`、`trim_space`→`trim`、
  `is_some()`→`is Some(_)`、`view`→`exact_view`；`{}`→`Map([])`；
  `cli/cli_test.mbt` 转白盒 `cli_wbtest.mbt` 并在 `moon.pkg` 用 `for "wbtest"`。
- **验证**：`moon check --deny-warn` exit 0（js / native 均 0 warnings）；
  `moon fmt --check` exit 0；`moon test` 双后端 95/95。

### FIXED

修复于 2026-12-17（第五轮）。验证命令：`moon check --deny-warn`（exit 0）。

---

*本账本按发现时间追加，不做追改。*
## BUG-9 [2026-12-17] `--format junit/json` 的 stdout 混入人类文本，机器可读输出不是合法文档

- **现象**：`check … --format junit > report.xml` 得到的 XML 在 `</testsuites>` 之后还有
  「证据记录 N 条｜覆盖率 …」与一段 Markdown 覆盖率表，XML 解析器直接判非法；
  `--format json` 同理无法被 `ConvertFrom-Json` / `jq` 吃。
- **原因**：`dispatch` 只对报告正文用 `render_chosen`，其余辅助行统一 `println`，没有格式感知。
- **处置**：新增 `is_machine_format`（json/junit/xml）与 `emit_human`；机器格式下辅助信息走
  `eprintln`，stdout 只留报告正文；markdown 仍全程 stdout。
- **验证**：`check examples/library-self-check.yaml --format junit > temp/r6-junit.xml`
  → `[xml]` 解析通过（tests=5）；`--format json` → JSON 解析通过（pass=5/5）。

### FIXED

修复于 2026-12-17（第六轮）。锁：`cli/cli_wbtest.mbt` 的 `is_machine_format_splits_report_from_diagnostics`。

## BUG-10 [2026-12-17] 多余位置参数被静默忽略（`check a.yaml b.yaml` 只跑第一份）

- **现象**：给 `check` 传两个契约路径，进程 exit 0，实际只执行第一份，第二份无声丢弃。
  `explain` 多给参数同样无提示。
- **原因**：`parse_args` 只取 `args[1]`（explain 取 `[1]`/`[2]`），其余位置参数不校验。
- **处置**：新增 `count_positionals`（跳过 `--format` 取值与 `--emit-omega` 可选路径）与
  `validate_positionals`（期望数：check 1 / explain 2 / coverage 1），不符即退出码 3 并点名。
- **验证**：`check examples/library-self-check.yaml extra.yaml` → exit 3，
  「多余的位置参数：期望 1 个，实际 2 个」。

### FIXED

修复于 2026-12-17（第六轮）。锁：`cli/cli_wbtest.mbt` 的 `count_positionals_skips_flag_values`
与 `validate_positionals_rejects_extra`。

## BUG-11 [2026-12-17] Markdown 报告重复输出 `## 覆盖率` 小节

- **现象**：`check … --format markdown` 的 stdout 里 `## 覆盖率` 表格出现两次——一次来自
  `report.to_markdown` 正文，一次来自 CLI 的 `format_coverage_report`。
- **原因**：CLI 追加明细时未判断所选格式的报告正文是否已含该小节。
- **处置**：人读格式不再追加（正文已有）；机器格式把明细作为诊断走 stderr。
- **验证**：`check examples/library-self-check.yaml --format markdown` → `## 覆盖率` 计数 = 1。

### FIXED

修复于 2026-12-17（第六轮）。锁：`report/report_test.mbt` 的 `markdown_coverage_detail`
新增 `split("## 覆盖率").collect().length() == 2` 断言。

## BUG-12 [2026-12-17] `contract.validate` 漏豁免成对校验，与解析层口径分裂

- **现象**：解析层对「`expires` 与 `waiver_reason` 只给其一」报错，但 `validate` 不报——
  手工构造的 `Contract`（测试 / 其它包）可绕过解析层造出无理由豁免。
- **原因**：`validate` 是后加的兜底层，只覆盖了 id/desc/判据必填参数，漏了 §3.2 的豁免约束。
- **处置**：`validate` 补「豁免必须同时给出 expires 与 waiver_reason」；解析层与校验层同口径。
- **验证**：`contract_test.mbt` 的 `validate_rejects_half_waiver`（1 条问题）与
  `validate_accepts_paired_waiver`（0 条问题）。

### FIXED

修复于 2026-12-17（第六轮）。锁：`contract/contract_test.mbt` 两条对应用例。

## BUG-13 [2026-12-17] `EvidenceStore::from_json` 静默接受重复 id，`get` 只命中旧记录

- **现象**：把含两条同 id 证据的 JSON 载入，`from_json` 返回 Ok、集合里两条都在，
  但 `get(id)` 永远命中第一条——用新证据覆盖旧证据，违反「只写不删」。
- **原因**：反序列化走低层 `append`（不校验唯一性），而不是 `append_unique`。
- **处置**：`from_json` 改用 `append_unique`，重复 id 返回错误且不落库。
- **验证**：`evidence_test.mbt` 的 `evidence_from_json_rejects_duplicate_id`。

### FIXED

修复于 2026-12-17（第六轮）。锁：`evidence/evidence_test.mbt` 的 `evidence_from_json_rejects_duplicate_id`。

## BUG-14 [2026-12-17] JSON / JUnit 报告不转义字符串，理由带引号即产出半截文档

- **现象**：`json-path` 的 `expect_value` 或 `waiver_reason` 里出现 `"` 时，
  `--format json` 的输出被 `json.load` 判为解析失败；JUnit 的同名属性出现 `"` / `<` 时
  XML 解析器直接报错。CI 拿到的是坏文件而不是判定结论。
- **原因**：`to_json` 把 `contract` / `id` / `reason` / `evidence_id` 原样拼进字符串；
  `to_junit_xml` 的属性值同理未转义（`json_escape` 只用在 Omega 渲染上）。
- **处置**：`to_json` 全字段走 `json_escape`；新增 `xml_escape` 供 JUnit 属性使用。
- **验证**：`report_test.mbt` 的 `json_escapes_verdict_fields` 与 `junit_escapes_attributes`；
  端到端 `check temp/r7-quote.yaml --format json|junit` 两路解析器均通过。

### FIXED

修复于 2026-12-17（第七轮）。锁：`report/report_test.mbt` 的 `json_escapes_verdict_fields`
与 `junit_escapes_attributes`。

## BUG-15 [2026-12-17] 机器可读格式下 `--emit-omega` 无路径时把语料追加到 stdout

- **现象**：`check x.yaml --emit-omega`（默认格式就是 json）的 stdout 同时出现报告正文与
  Omega 语料；重定向得到「JSON + 一行 JSON」，解析器只吃得下第一段。
- **原因**：`--emit-omega` 的 stdout 分支没看所选格式；且目的地校验缺失，直到渲染之后才
  发现参数不合法，错误信息自己又把 stdout 弄脏。
- **处置**：新增 `omega_may_use_stdout` / `validate_omega_stdout`；机器可读格式下必须给路径，
  校验在**跑契约之前**执行，错误信息走 stderr。
- **验证**：`check examples/library-self-check.yaml --emit-omega` → exit 3、stdout 0 字节；
  `--format markdown --emit-omega` → exit 0、语料在 stdout。

### FIXED

修复于 2026-12-17（第七轮）。锁：`cli/cli_wbtest.mbt` 的 `omega_stdout_only_for_human_format`
与 `validate_omega_stdout_fails_closed`。


## BUG-16 [2026-12-18] 旗标写在位置参数之前时，check 把 `--format` 当成契约路径

- **现象**：`moon run cli -- check --format markdown examples/library-self-check.yaml`
  输出「错误：契约文件不存在：--format」，退出码 3。参数完全合法，命令却跑不了。
- **原因**：`parse_args` 按 `args[1]` 取契约路径，没有跳过旗标与其取值。
- **处置**：新增 `cli.positionals`（按顺序抽非旗标 token，含子命令），`parse_args` 与
  `count_positionals` 同源改走它；`count_positionals` = 位置参数数 - 1（去掉子命令）。
- **验证**：`cli_wbtest.mbt` 的 `parse_args_flag_before_positional` 与
  `positionals_keeps_order_and_skips_flags`；端到端 `check --format markdown <契约>` exit 0。

### FIXED

修复于 2026-12-18（第八轮）。锁：`cli/cli_wbtest.mbt` 的 `parse_args_flag_before_positional`。

## BUG-17 [2026-12-18] 重复旗标被静默丢弃，只有一个生效

- **现象**：`check c.yaml --format json --format junit` 只按第一个 `json` 输出，
  用户按参数表以为拿到了 JUnit。
- **原因**：`validate_flags` 只判「是否已知」，不判出现次数；取值解析也只取第一个。
- **处置**：`validate_flags` 统计每个已知旗标的出现次数，>1 即报「重复旗标」并返回退出码 3。
- **验证**：`cli_wbtest.mbt` 的 `validate_flags_rejects_duplicate`；
  端到端同命令 exit 3 且点名 `--format`。

### FIXED

修复于 2026-12-18（第八轮）。锁：`cli/cli_wbtest.mbt` 的 `validate_flags_rejects_duplicate`。

## BUG-18 [2026-12-18] 机器可读格式下运行前错误写进 stdout，重定向得到非空坏文件

- **现象**：`check --format json missing.yaml > out.json` 的 `out.json` 是一行中文错误，
  不是 JSON；CI 无法区分「报告坏了」与「参数错了」。
- **原因**：参数校验 / 契约加载 / 契约校验 / 证据写入失败的错误一律 `println`，
  没看目标格式；`contract_ok` 的违规清单同样直接写 stdout。
- **处置**：新增 `error_goes_to_stderr`，`dispatch` 先算目标格式（解析不出按人读处理），
  `contract_ok` 增加 `machine` 形参，所有运行前错误改走 `emit_human`。
- **验证**：`cli_wbtest.mbt` 的 `error_goes_to_stderr_follows_machine_format`；
  端到端 `check --format json missing-contract.yaml` → exit 3、stdout 0 字节。

### FIXED

修复于 2026-12-18（第八轮）。锁：`cli/cli_wbtest.mbt` 的
`error_goes_to_stderr_follows_machine_format`。

## BUG-19 [2026-12-18] native 后端 command-exists 恒判红（未接线命令解析）

- **现象**：同一份 `examples/extended-checks.yaml`，js 后端 `moon-on-path` pass，
  native 后端 fail（理由「命令不存在或不可执行：moon」）——环境没变，结论随后端变。
- **原因**：`native_which` 是 `ignore(name); ""` 的占位实现；js 侧另走 `where`/`which`
  subprocess，两套规则本就是两条路。
- **处置**：新增纯函数 `which_candidates`（PATH 文本 → 候选路径）与共享探测
  `which_with_path` / `which_from_env`；native 走 `@env.get_env_var("PATH")` + `OS` 判平台，
  js 走 `process.env.PATH` + `process.platform`。js 不再 spawn `where`/`which`。
- **验证**：`exec/runtime_wbtest.mbt` 的 `which_candidates_*` 四条；
  端到端 `moon run cli --target native -- check examples/extended-checks.yaml` exit 0，
  `moon-on-path` pass，证据 `found=C:\Users\victo\.moon\bin\moon.exe`。

### FIXED

修复于 2026-12-18（第八轮）。锁：`exec/runtime_wbtest.mbt` 的 `which_candidates_posix` /
`which_candidates_windows_expands_extensions` / `which_candidates_keeps_trailing_separator` /
`which_candidates_skips_empty_segments`。

## BUG-20 [2026-12-18] Markdown 表格不转义 `|` 与换行，理由带竖线即拆坏表格

- **现象**：`file-content` 判据的 `contains: "a|b"` 失败时，Markdown 报告那一行被切成
  多列；命令 stdout 带换行时表格行被拦腰截断，后续列错位。
- **原因**：`to_markdown` 把 `id` / `reason` / `evidence_id` 原样拼进表格单元格。
  同族的 `json_escape` 也漏了 `\b` / `\f` 两个 < 0x20 控制字符。
- **处置**：新增 `md_cell_escape`（`|`→`\|`、换行→`<br>`、回车丢弃）；`report` 与
  `evidence` 的 `json_escape` 补 `\b` / `\f`。
- **验证**：`report_test.mbt` 的 `markdown_escapes_table_cells`（锁「每条验收项恰好一行」）；
  端到端 `check temp/r8-pipe.yaml --format markdown` 输出 `a\|b`。

### FIXED

修复于 2026-12-18（第八轮）。锁：`report/report_test.mbt` 的 `markdown_escapes_table_cells`。
## BUG-21 [2026-12-18] 契约 spec 里的未知字段被静默忽略，`sha256x` 拼错即让哈希校验消失

- **现象**：`spec: {path: x, sha256x: abc}` 解析成功，`sha256` 读成空串，file 判据退化为
  「文件存在即 pass」，报告与「哈希匹配」时逐字相同。验收项层 `expire` 拼错让豁免静默失效
  （只报「豁免必须成对」，不给拼写线索）；顶层多余字段被无声忽略。
- **原因**：解析层只用 `get` 取已知键，从不反问「还有哪些键」。
- **处置**：新增 `top_keys` / `criterion_keys` / `spec_keys` 三张已知字段表与
  `unknown_keys` / `unknown_text`，顶层、验收项、`spec` 三层逐层报
  「第 N 行：…未知字段：X」并以退出码 3 结束。
- **验证**：`contract/contract_test.mbt` 的 `parse_fail_unknown_spec_field` /
  `parse_fail_unknown_criterion_field` / `parse_fail_unknown_top_level_field`；
  端到端 `check temp/r9-unknown.yaml` exit 3。

### FIXED

修复于 2026-12-18（第九轮）。锁：`contract/contract_test.mbt` 的 `parse_fail_unknown_spec_field` /
`parse_fail_unknown_criterion_field` / `parse_fail_unknown_top_level_field`。

## BUG-22 [2026-12-18] `json_escape` 漏转义部分 < 0x20 控制字符，带 ANSI ESC 的报告即非法 JSON

- **现象**：`reason` / `raw` 里出现 ESC（0x1B）、NUL、0x01..0x1F 时，`report.to_json` 与
  `evidence.to_json` 原样输出，`json.load` 当场失败；证据只写不删，坏一次就再也
  `from_json` 不回来。
- **原因**：`json_escape` 只处理引号 / 反斜杠 / `\n` / `\r` / `\t` / `\b` / `\f`，
  其余控制字符落进 `_ =>` 原样拼接。
- **处置**：新增 `hex_digit` / `unicode_escape`，其余 < 0x20 字符一律编码成 `\u00XX`。
- **验证**：`report/report_test.mbt` 的 `json_escapes_control_chars`；
  `evidence/evidence_test.mbt` 的 `evidence_roundtrip_control_chars`（ESC/NUL 往返还原）。

### FIXED

修复于 2026-12-18（第九轮）。锁：`report/report_test.mbt` 的 `json_escapes_control_chars` /
`evidence/evidence_test.mbt` 的 `evidence_roundtrip_control_chars`。

## BUG-23 [2026-12-18] `exec.head` 用 `String::exact_view` 截断，切点落在代理对中间会 panic

- **现象**：命令 stdout 超过 200 个 UTF-16 单元且截断点落在 emoji 代理对中间时直接崩溃
  ——「摘一段证据」变成 CLI 崩掉。
- **原因**：`head` 用 `exact_view(start=0, end=n)` 做单元级截断，文档写明切分代理对会 panic。
- **处置**：改为按字符逐个累积，取满 n 个字符即停。
- **验证**：`exec/executor_test.mbt` 的 `command_summary_truncates_emoji_safely`
  （300 个 emoji → 摘要恰 200 字符、不 panic）。

### FIXED

修复于 2026-12-18（第九轮）。锁：`exec/executor_test.mbt` 的 `command_summary_truncates_emoji_safely`。

## BUG-24 [2026-12-18] 豁免项缺 `owner` 仍被接受，无主豁免悄悄出现在报告里

- **现象**：契约写了 `expires` + `waiver_reason` 但没写 `owner`，照样解析成功并判 `waived`；
  到期没人销账、出事没人跟进，报告却把它当成「已登记豁免」。
- **原因**：规格 §3.1 把 `owner` 写成豁免项必填，但 `parse_contract` 与 `contract.validate`
  只校验了 `expires` / `waiver_reason` 成对，没校验 owner。
- **处置**：解析层在成对校验之后要求 `expires != "" ⇒ owner != ""`，`validate` 同口径补一条。
- **验证**：`contract_test.mbt` 的 `parse_fail_waiver_without_owner` /
  `validate_rejects_waiver_without_owner`；端到端 `check temp/r10-waiver-no-owner.yaml` exit 3。

### FIXED

修复于 2026-12-18（第十轮）。锁：`contract/contract_test.mbt` 的
`parse_fail_waiver_without_owner` 与 `validate_rejects_waiver_without_owner`。

## BUG-25 [2026-12-18] metric 缺 `path` 解析通过、运行期才判红，规格 §4.4 也没写 `path`

- **现象**：`kind: metric` 只给 `metric` + `threshold` 即可解析成功，跑起来必然
  `observed=source-empty` 判红；而规格 §4.4 的示例与规则都没提 `path`，还写着
  「三个字段都必填（metric / compare / threshold）」——与解析器「compare 可缺省」自相矛盾。
- **原因**：执行器从 `spec.path` 读指标值，解析层却把 `path` 当可选字段；文档停留在旧形状。
- **处置**：metric 分支在 threshold 之后强制 `path` 非空，`validate` 补「未给出 path」；
  规格 §4.4 补 `path` 必填、取值口径（首个可解析数值字面量）与 `compare` 缺省 `gte`。
- **验证**：`contract_test.mbt` 的 `parse_fail_metric_without_path` /
  `validate_rejects_metric_without_path`；端到端 `check temp/r10-metric-no-path.yaml` exit 3。

### FIXED

修复于 2026-12-18（第十轮）。锁：`contract/contract_test.mbt` 的
`parse_fail_metric_without_path` 与 `validate_rejects_metric_without_path`。

## BUG-26 [2026-12-18] 证据链只按 criterion_id 匹配，判定引用的证据 id 不存在也算「链条闭合」

- **现象**：store 里有一条 `c1@stale`（criterion_id=c1）的历史记录，而本次判定的
  `evidence_id` 是 `c1@exit=0`；`verify_chain` 返回零问题，CLI 不报断链——判定与证据
  各说各话，报告仍显示链条闭合。
- **原因**：`verify_chain` 用「同 criterion_id 下存在任意记录」判「有证据」，没有对齐
  判定实际引用的 `<criterion_id>@<observed>`。
- **处置**：改为要求 `store.get(c.id + "@" + r.observed)` 命中；缺失即点名期望 id。
- **验证**：`evidence_test.mbt` 的 `evidence_chain_rejects_mismatched_evidence_id`。

### FIXED

修复于 2026-12-18（第十轮）。锁：`evidence/evidence_test.mbt` 的
`evidence_chain_rejects_mismatched_evidence_id`。

## BUG-27 [2026-12-18] metric 数值抽取遇 `1.2.3` 报「未找到数值」、遇 `1e5` 静默读成 1

- **现象**：指标来源文件写 `version 1.2.3` 时判红「指标来源中未找到数值」（文件里明明有数）；
  写 `1e5` 时把指数当断点，读到 `1` 并按 1 判——静默读错比报错更危险。
- **原因**：`first_number` 逐字符拼接后整段 `parse_double`，遇到第二个点 / 指数符号即丢弃整段；
  `e` 在扫描起点也被当成数值字符（`version` 的首字母会把扫描带偏）。
- **处置**：先截「数值可能字符」段（`e`/`E` 只在数值开始后才计入），再从右收缩到首个可解析前缀。
- **验证**：`exec/runtime_wbtest.mbt` 的 `first_number_stops_at_second_dot` /
  `first_number_returns_none_without_number`；端到端 `check temp/r10-metric-multidot.yaml` exit 0。

### FIXED

修复于 2026-12-18（第十轮）。锁：`exec/runtime_wbtest.mbt` 的
`first_number_stops_at_second_dot` 与 `first_number_returns_none_without_number`。

## BUG-28 [2026-12-19] 带 UTF-8 BOM 的契约解析失败，报「顶层未知字段：﻿name」

- **现象**：用记事本或 PowerShell 5.1 `Set-Content -Encoding utf8` 生成的契约（带 BOM）
  直接跑 `check` 得到退出码 3：`第 1 行：顶层未知字段：﻿name（可用字段：name / criteria）`
  ——字段看起来完全正确，错误信息把维护者引向拼写而非编码。
- **原因**：YAML 解析器把 BOM 当成第一个键的一部分（`\uFEFFname`），未知字段校验命中。
- **处置**：新增 `strip_leading_bom`，`parse_contract` 入口先剥掉开头的 U+FEFF（只剥开头；
  正文中间的 U+FEFF 是合法内容，不动）。
- **验证**：`contract/contract_test.mbt` 的 `parse_accepts_utf8_bom`；
  端到端 `check temp/r11-bom.yaml`（UTF-8 BOM 写入）exit 0（1/1）。

### FIXED

修复于 2026-12-19（第十一轮）。锁：`contract/contract_test.mbt` 的 `parse_accepts_utf8_bom`。

## BUG-29 [2026-12-19] CLI 从第一个已知子命令截断参数：旗标被静默丢弃、未知子命令报「缺少子命令」

- **现象**：`moon run cli -- --format markdown check c.yaml` 实际输出默认 JSON（旗标被丢）；
  `moon run cli -- chek c.yaml` 报「缺少子命令；可用子命令…」，完全没提拼错的 `chek`。
- **原因**：`main` 遍历原始 argv，从**第一个已知子命令**开始收参数，之前的一切被丢弃；
  `parse_args` 的「未知子命令」分支从 `main` 根本走不到。
- **处置**：新增 `user_args`——只剥运行时前缀（js 的 `node <cli.js>`、native 的 `<exe>`），
  其余参数原样交给 `parse_args` / `positionals`。未知子命令与前置旗标都回归 fail-closed / 位置无关。
- **验证**：`cli/cli_wbtest.mbt` 的 `user_args_strips_runtime_prefix` /
  `user_args_keeps_flag_before_subcommand`；端到端两条命令的实测输出见
  `reports/2026-12-19-自主迭代⑪-report.md`。

### FIXED

修复于 2026-12-19（第十一轮）。锁：`cli/cli_wbtest.mbt` 的 `user_args_strips_runtime_prefix` 与
`user_args_keeps_flag_before_subcommand`。

## BUG-30 [2026-12-19] metric 证据摘要不截断，大来源文件整段进入报告

- **现象**：metric 判据的来源文件很大时，`CriterionResult.summary` 原样携带整段文本，
  JSON / Markdown 报告体积随来源文件线性膨胀。
- **原因**：其他执行器的 `summary` 都走 `head(…, 200)`，metric 分支漏了这一步
  （只做了 `trim()`）。
- **处置**：metric 的 `summary` 改为 `head(ft.text.trim().to_owned(), 200)`，与命令 / http 同口径。
- **验证**：`exec/executor_test.mbt` 的 `metric_summary_truncates_long_source`（300+ 字符源 → 摘要恰 200 字符）。

### FIXED

修复于 2026-12-19（第十一轮）。锁：`exec/executor_test.mbt` 的 `metric_summary_truncates_long_source`。

## BUG-31 [2026-12-19] 可选字段给了非标量被静默读成空串：约束降级为「没给」

- **现象**：`spec: {path: x, sha256: [abc]}` 解析成功且判定 pass——`sha256` 被读成空串，
  「哈希必须匹配」降级成「文件存在即过」。`matches: {pattern: a}`、`owner: {team: x}`
  同理（内容断言与豁免责任静默失效）。报告没有任何提示。
- **原因**：`contract` 包的 `opt_string` 在 `scalar_text` 返回 `None`（映射/序列）时回退空串，
  与「字段没写」不可区分——和 BUG-21（字段名拼错）同一类假 GREEN，只是入口不同。
- **处置**：`opt_string` 换成 `opt_scalar`（返回 `Result`），`owner` / `expires` /
  `waiver_reason` / `workdir` / `stdout_contains` / `artifact` / `sha256` / `matches` /
  `expect_field` / metric `path` / `contains` / `not_contains` 遇非标量即解析失败（带行号）。
- **验证**：`contract/contract_test.mbt` 的 `parse_fail_non_scalar_sha256` /
  `parse_fail_non_scalar_matches` / `parse_fail_non_scalar_owner`；端到端
  `check temp/r12-nonscalar.yaml` exit 3 并点名字段。

### FIXED

修复于 2026-12-19（第十二轮）。锁：`contract/contract_test.mbt` 的三条 `parse_fail_non_scalar_*`。

## BUG-32 [2026-12-19] 参数解析失败的错误无条件打 stdout，违反运行前错误分流

- **现象**：`check --format json`（缺契约路径）exit 3，但错误行出现在 **stdout**——
  stdout 非空且不可解析。规格 §8 承诺「运行前的错误同样分流：机器格式下 stdout 零字节」，
  实现只覆盖了 `dispatch` 内部的错误，`main` 里 `parse_args` 的失败（缺少子命令、
  未知子命令、位置参数不足）仍是裸 `println`。
- **原因**：格式分流发生在 `dispatch`，而 `parse_args` 在 `main` 里先于 `dispatch` 执行，
  错误路径没经过 `emit_human`。
- **处置**：新增 `cli.machine_for_args`（由 `--format` 推断目标流，未给默认 json、格式非法
  按人读），`main` 的 `parse_args` 失败分支改走 `emit_human(machine_for_args(args), …)`；
  `dispatch` 的初始分流复用同一函数，两处口径不漂移。
- **验证**：`cli/cli_wbtest.mbt` 的 `machine_for_args_routes_parse_errors`；端到端
  `check --format json` 缺路径 → exit 3、stdout 0 字节、错误在 stderr；
  `--format markdown` 时错误仍在 stdout。

### FIXED

修复于 2026-12-19（第十二轮）。锁：`cli/cli_wbtest.mbt` 的 `machine_for_args_routes_parse_errors`。

## BUG-33 [2026-12-19] `compare` 给非标量被静默落回缺省 gte：比较方向被换掉而报告无痕

- **现象**：`spec: {metric: m, compare: {gte: true}, threshold: 100, path: f}` 解析成功，
  判定按 `>=` 跑。实测 `check temp/r13-compare-map.yaml --format markdown` exit 1，
  理由写「5 >= 100 不成立」——用户写的比较方向没生效，拿到的是另一个方向上的结论。
- **原因**：`contract.build_spec` 里 Metric 分支的 `compare` 用 `scalar_text` 取值，
  `None`（映射/序列）分支直接给 `@core.CompareOp::Gte`，与「没写 compare」不可区分。
  这是 BUG-31（可选字段非标量）的漏网字段：`compare` 是枚举而非可选字符串，上一轮没覆盖。
- **处置**：`None` 分支改为解析错误 `验收项 <id> 的 compare 必须是标量`（带行号）；
  只有**缺字段**才走缺省 `gte`。
- **验证**：`contract/contract_test.mbt` 的 `parse_fail_non_scalar_compare`（负）
  与 `parse_metric_defaults_compare_gte`（正：缺省仍是 gte）；
  端到端 `check temp/r13-compare-map.yaml` exit 3 并点名。变异对照：把分支改回 `Gte`
  后 `moon test -p contract` 报 `parse_fail_non_scalar_compare` 失败（38 条中 1 红）。

### FIXED

修复于 2026-12-19（第十三轮）。锁：`contract/contract_test.mbt` 的
`parse_fail_non_scalar_compare` + `parse_metric_defaults_compare_gte`。

## BUG-34 [2026-12-19] JUnit 属性里的 < 0x20 控制字符让整份 XML 不可解析

- **现象**：`check temp/r13-ctrl.yaml --format junit > x.xml`（`json-path` 的实际值里含
  ANSI ESC 0x1B 与 NUL）exit 1，但产物无法解析——实测 `XmlDocument` 报
  「“” (十六进制值 0x1B) 是无效的字符，第 5 行，位置 42」。CI 收集器因此读不到任何结论。
  同时 `testsuite` 层缺 `skipped` 属性：`testsuites` 说 skipped=1，单 suite 消费者读到的是「没有跳过」。
- **原因**：`report.xml_escape` 只转义 `& < > "` 与 `\t \n \r`，其余控制字符原样写出；
  而 XML 1.0 **连字符引用都不允许**这些字符（`&#27;` 同样非法），「转义成实体」也救不回来。
  `skipped` 只写在 `testsuites` 上，`testsuite` 那行漏了。
- **处置**：`xml_escape` 对 < 0x20 且非 `\t/\n/\r` 的字符**丢弃**（保留可读部分，
  不伪造转义）；`to_junit_xml` 的 `testsuite` 补 `skipped`（= skip + waived，与上层同口径）。
- **验证**：`report/report_test.mbt` 的 `junit_drops_illegal_control_chars` 与
  `junit_testsuite_carries_skipped_count`；端到端 `check temp/r13-ctrl.yaml --format junit`
  产物被 `[xml]` 解析通过（message 保留 `[31mredtail`），`check examples/waiver-allow.yaml`
  两层 skipped 均为 1。变异对照：把 `xml_escape` 改回原样拼接后
  `moon test -p report` 报 `junit_drops_illegal_control_chars` 失败（12 条中 1 红）。

### FIXED

修复于 2026-12-19（第十三轮）。锁：`report/report_test.mbt` 的
`junit_drops_illegal_control_chars` + `junit_testsuite_carries_skipped_count`。

## BUG-35 [2026-12-19] 证据 id 与 criterion_id 不绑定：链条读作闭合，回查却找不到观察值

- **现象**：一条 `id: stray-1`、`criterion_id: c1` 的证据记录，`verify_chain` 只查
  「验收项存在」与「判据种类一致」两关，两关全过 ⇒ 链条判定闭合。而规格 §6.1 要求
  证据 id 等于 `<criterion_id>@<observed>`——这条记录的 id 指向不了 c1 的任何观察值。
- **原因**：第 10 轮把校验从「同 criterion_id 下有任意记录」收紧为「判定引用的
  `<criterion_id>@<observed>` 必须存在」，堵住了「历史记录冒充本次证据」，但没反向校验
  **既有记录自己的 id 形状**——串了字段（手工写入、其它工具生成）的记录仍能过关。
- **处置**：`verify_chain` 增加一条：`id` 必须以 `criterion_id + "@"` 开头，否则点名
  `证据 <id> 的 id 与验收项 <criterion_id> 不对应（应为 <criterion_id>@<observed>）`。
- **验证**：`evidence/evidence_test.mbt` 的 `evidence_chain_rejects_misbound_id`（负）
  与 `evidence_chain_accepts_well_bound_id`（正）。变异对照：删掉该分支后
  `moon test -p evidence` 报 `evidence_chain_rejects_misbound_id` 失败（17 条中 1 红）。

### FIXED

修复于 2026-12-19（第十三轮）。锁：`evidence/evidence_test.mbt` 的
`evidence_chain_rejects_misbound_id` + `evidence_chain_accepts_well_bound_id`。

## BUG-36 [2026-12-19] 契约 `skip` 不可达：规格有一档结论，DSL 写不出来

- **现象**：规格 §6 把「契约显式跳过 ⇒ `skip`」列为一档判定状态，`report` 三格式也都渲染
  `skip`（JUnit 甚至已把它算进 `skipped`），但契约里写 `skip: true` 直接报
  「第 6 行：验收项未知字段：skip（可用字段：id / desc / severity / kind / spec / owner /
  expires / waiver_reason）」。整条链上只有库内 `core.judge(..., skipped)` 能触发这一档，
  CLI 侧恒传空集合 ⇒ 对用户而言 `Skip` 是**死代码**；想表达「本条在本环境不适用」只能
  退化成豁免（要编一个到期日）或干脆删掉验收项（覆盖率数字被稀释）。
- **原因**：`criterion_keys()` 的已知字段表里没有 `skip`，解析层因此按未知字段拒掉。
  更深一层是**缺护栏**：直接放开 `skip` 会开出一个「自报不适用」的绕过口——
  一个 `severity: blocker` 的验收项被 `skip` 掉，整体照样 exit 0，门禁形同虚设。
- **处置**：① 解析层收 `skip`，**只认布尔**（`skip: "yes"` 与「没写」在读取侧难分，
  静默当 false 会让作者以为跳过了、判据照跑）；② 三条护栏 + `contract.validate` 同口径：
  `skip` 必须给出 `owner`、不得与 `expires`/`waiver_reason` 混用、**blocker 不允许 skip**
  （要放行阻断项只能走带 owner 的豁免，门禁被放过必须留名）；③ `core.Criterion` 增 `skip`
  字段；④ `@exec.run_all_skipping` 让跳过项**不执行**（跳过不是「跑完改写结论」：
  命令不该被拉起、文件不该被读，跳过也不该有证据）；⑤ CLI `collect_skips` 接线 `judge`；
  ⑥ 规格新增 §3.3 与 §5 四行错误口径，§6.1 补「跳过项不需要证据」。
- **验证**：`contract/contract_test.mbt` 的 `parse_skip_true_sets_flag` /
  `parse_skip_false_is_default` / `parse_skip_non_bool_rejected` / `parse_skip_rejects_blocker` /
  `parse_skip_conflicts_with_waiver` / `parse_skip_requires_owner` / `validate_rejects_skip_violations`；
  `exec/executor_test.mbt` 的 `run_all_skipping_does_not_execute`；
  `cli/cli_wbtest.mbt` 的 `collect_skips_only_flagged`。端到端 `examples/skip-partial.yaml`：
  markdown 汇总 `pass=1 fail=0 skip=1`、证据仅 1 条（http 判据确实没发包）、
  JSON `judged=2/chain=0`、JUnit `tests=2 failures=0 skipped=1` 且第二个 testcase 带 `<skipped/>`。
  变异对照：把 `Some(@yaml.Yaml::Boolean(b)) => b` 改回 `=> false` ⇒ contract 4 条红
  （parse_skip_true_sets_flag / parse_skip_rejects_blocker / parse_skip_conflicts_with_waiver /
  parse_skip_requires_owner）。

### FIXED

修复于 2026-12-19（第十四轮）。锁：`contract/contract_test.mbt` 的 7 条 `skip` 用例 +
`exec/executor_test.mbt::run_all_skipping_does_not_execute` + `cli/cli_wbtest.mbt::collect_skips_only_flagged`。

## BUG-37 [2026-12-19] `command-exists` 把目录当成命令：`path_exists` 对目录也为真

- **现象**：`spec: {program: docs}`（仓根正好有一个 `docs/` 目录）判成 **pass**，
  证据写成 `found=docs`。实测：`check temp/p14-dir.yaml --format json` 给出
  `{"status":"pass","reason":"判据满足且有证据","evidence_id":"dir-as-command@found=docs"}`。
  这条判据的语义是「命令可被解析到一个可执行文件」，而它被一份目录名满足了。
- **原因**：`which_with_path` 的两处探测都用 `@fs.path_exists`——它对目录同样返回 true。
  先认原样路径那一支让 `docs` 当场命中；PATH 逐目录探测那一支同理，一个同名目录会排在
  真正的 `.exe` 之前被采信。这是「证据优先」纪律里最要命的一类：报告**有**证据，
  但证据本身是错的，判定内核无法识别。
- **处置**：把「候选是文件」抽成注入的谓词 `is_file : (String) -> Bool`（`which_with`），
  真实实现 `is_file_path` 走 `@fs.is_file`（读不到/是目录 ⇒ false），双后端经
  `which_with_path` 进入同一套规则。可执行位**不校验**（Windows 无该概念，跨平台口径无法统一），
  规格 §4.6 写明这条边界。
- **验证**：`exec/runtime_wbtest.mbt` 的 `which_rejects_directory_candidate`（负）、
  `which_accepts_file_candidate`（正）、`which_does_not_trust_non_file_original_path`（原样路径非文件时继续查 PATH）。
  端到端 `check temp/p14-dir.yaml` 由 pass 转 fail（理由「命令不存在或不可执行：docs」），
  而 native 后端 `check examples/extended-checks.yaml` 仍 exit 0（`found=...\moon.exe`）。
  变异对照：`which_with` 首行 `if is_file(name)` 改回 `if @fs.path_exists(name)` ⇒
  `which_rejects_directory_candidate` 红（`"docs" != ""`）。

### FIXED

修复于 2026-12-19（第十四轮）。锁：`exec/runtime_wbtest.mbt` 的
`which_rejects_directory_candidate` + `which_accepts_file_candidate` + `which_does_not_trust_non_file_original_path`。

## BUG-38 [2026-12-20] `desc:` 留空被解析层放行：错误丢到第二道门，且没有行号

- **现象**：`desc:`（值留空）的契约解析**成功**，跑到 `contract.validate` 才报
  `契约校验失败：  - 验收项 c1 缺少 desc`——没有行号，措辞也与解析层其它错误不同源。
  实测：`check temp/r15-desc-empty.yaml` exit 3、无「第 N 行」。
- **原因**：`scalar_text` 把 `@yaml.Yaml::Null` 读成 `Some("")`，于是「给了 desc 但值为空」
  与「给了 desc」在读取侧完全一样；解析层只判 `None`（缺字段），不判空串。
  规格 §1 早已写明 `desc` 不得为空、§5 要求每条结构错误带行号——两处都没兑现。
- **处置**：解析期在读到 `desc` 后立即判空：`第 N 行：验收项 <id> 的 desc 不得为空`
  （行号口径与同文件其它验收项级错误一致，指向该验收项的 `id` 行）。
  `validate` 的原口径保留——它是给**手工构造** `Contract` 兜底的第二道门，不替代解析层。
- **验证**：`contract/contract_test.mbt` 的 `parse_fail_empty_desc_has_line`。
  端到端 `check temp/r15-desc-empty.yaml` exit 3 且带「第 3 行」。
  变异对照：把该护栏置 `false &&` ⇒ contract 1 条红。

### FIXED

修复于 2026-12-20（第十五轮）。锁：`contract/contract_test.mbt` 的 `parse_fail_empty_desc_has_line`。

## BUG-39 [2026-12-20] `kind:` / `severity:` 留空报「未知…：」：没有值、没有验收项、没有行号

- **现象**：`kind:` 留空时报 `错误：未知判据种类：`——冒号后什么都没有；`severity:` 同理。
  实测 `check temp/r15-nullkind.yaml` / `temp/r15-nullsev.yaml` 均 exit 3、无「第 N 行」。
- **原因**：空串直接进了 `parse_kind("")` / `parse_severity("")`，走「未知值」分支；
  且该分支的行号用 `line_of(text, "kind: " + kind_name)`，值为空时 needle 退化成
  `"kind: "`——而行里只有 `kind:`（行尾无空格），定位必然落空 ⇒ 行号 0 ⇒ 无前缀。
  「漏填」与「拼错」是两类错误，报同一条信息等于把定位成本转嫁给维护者。
- **处置**：解析期先判空，分别报 `验收项 <id> 的 kind 不得为空` /
  `验收项 <id> 的 severity 不得为空`（带 item 行号）；「未知判据种类：<name>」只留给
  真正写了个不认识的种类。另新增 `line_of_empty_key`（找「键在、值却为空」的行），
  用于 `id:` 留空时补行号（`line_of("id: ")` 在值本就为空时同样必然落空）。
- **验证**：`contract/contract_test.mbt` 的 `parse_fail_empty_kind_names_item` /
  `parse_fail_empty_severity_names_item` / `parse_fail_empty_id_has_line`；
  端到端三份留空样本均 exit 3 且带行号。

### FIXED

修复于 2026-12-20（第十五轮）。锁：`contract/contract_test.mbt` 的
`parse_fail_empty_kind_names_item` + `parse_fail_empty_severity_names_item` + `parse_fail_empty_id_has_line`。

## BUG-40 [2026-12-20] `--help` 没有出路：想看用法，拿到的是一条退出码 3 的错误

- **现象**：`moon run cli -- --help` 输出 `错误：缺少子命令；可用子命令：check / explain / coverage`，
  退出码 3；`-h` 报「未知子命令：-h」；`help` 报「未知子命令：help」。
  用法只存在于源码 `main` 的注释与规格 §8 里，CLI 自己给不出来。
- **原因**：`positionals` 只在遇 `--` 前缀时跳旗标，`-h` / `help` 都落到「未知子命令」；
  `parse_args` 没有帮助分支，`dispatch` 也没有帮助出口——帮助根本不是一个命令。
- **处置**：新增 `Command::Help` + `wants_help` + `help_text`。口径两条：
  `--help` / `-h` **任何位置**成立且**优先于其余参数校验**（帮助是出口，不该因为别的
  参数拼错而报错）；裸词 `help` 只在**首位置参数**（子命令槽位）成立——否则
  `check help`（契约文件恰好叫 `help`）会被悄悄改成打印用法，用户以为跑了契约。
  帮助写 stdout、退出码 0；无参数调用仍是 3，但文案补上「（用 --help 查看用法）」。
  用法全文带五个退出码（退出码是契约的一部分，不该只藏在规格文件里）。
- **验证**：`cli/cli_wbtest.mbt` 的 `parse_args_help_flags` /
  `parse_args_help_word_only_in_subcommand_slot` / `help_text_lists_commands_and_exit_codes`。
  端到端 `--help` / `-h` / `help` / `check --help` 四路 exit 0 且首行为产品名。
  变异对照：把 `parse_args` 的帮助短路置 `false &&` ⇒ cli 2 条红。

### FIXED

修复于 2026-12-20（第十五轮）。锁：`cli/cli_wbtest.mbt` 的 `parse_args_help_flags` +
`parse_args_help_word_only_in_subcommand_slot` + `help_text_lists_commands_and_exit_codes`。

## BUG-41 [2026-12-20] README 退出码口径漂移：把「参数错误」写成退出码 2

- **现象**：README 快速上手一节写「2 参数或查询错误 / 3 契约或旗标非法」，而规格 §8 与实现
  都是「参数错误 ⇒ 3；2 只表示验收项 id 不存在」。照 README 写 CI 脚本的人会把「参数错了」
  当成「id 不存在」分去另一条分支。
- **原因**：退出码语义在规格、`help_text`、README 三处各写一份，README 那份从早期版本
  沿用下来没跟着 §8 修订（§8 早已把参数错误归到 3）。
- **处置**：README 改为与 §8 逐字对齐的五个退出码；`help_text` 也从同一份语义写全
  （本轮新增 BUG-40 时一并落地）。三处仍是人工维护，口径漂移不会自动报警——已记入
  CHANGELOG「遗留风险」。
- **验证**：`help_text_lists_commands_and_exit_codes` 锁住帮助里必须有「0 通过」「4 证据链断裂」；
  README 与 §8 的逐条比对见本轮报告。

### FIXED

修复于 2026-12-20（第十五轮）。锁：`cli/cli_wbtest.mbt` 的 `help_text_lists_commands_and_exit_codes`
+ 规格 §8 子命令表（人工比对）。

## BUG-42 [2026-12-20] Omega 语料追加把新记录黏到上一行，整份 JSONL 不可解析

- **现象**：`check … --emit-omega <既有语料>`，若既有文件末行**没有**换行，追加后得到
  `{"prev":1}{"schema":"omega-corpus/v0.1",…}`（实测 `temp/r16-corpus.jsonl`）。
  JSONL 的每一行本应是一个独立文档，两行黏在一起后**两行都读不回来**——
  既有的旧语料也被这次追加一起废掉。
- **原因**：`append_line` 直接 `existing + line + "\n"`，假定既有内容以换行结尾。
  语料文件可能由别的工具或人手写过，末尾有没有换行不在本工具控制之内。
- **处置**：既有内容非空且 `!has_suffix("\n")` 时先补一个 `\n` 分隔符；已有换行则不加，
  避免多出空行。规格 §8 的 `--emit-omega` 段补一句「追加保证是一整行」。
- **验证**：`cli/cli_wbtest.mbt` 的 `append_line_keeps_one_record_per_line`（末行无换行 /
  末行有换行两态，跑完删夹具）；端到端追加后文件恰为两行两条记录。
  变异对照：`sep` 改回空串 ⇒ cli 1 条红。

### FIXED

修复于 2026-12-20（第十六轮）。锁：`cli/cli_wbtest.mbt` 的 `append_line_keeps_one_record_per_line`。

## BUG-43 [2026-12-20] Markdown 报告未转义反斜杠：`a\|b` 变成 `a\\|b`，表格多切一列

- **现象**：理由里带反斜杠 + 竖线（`文件内容不含期望片段：a\|b`）时，Markdown 报告该行
  渲染成 `a\\|b`。CommonMark 把 `\\` 读成字面反斜杠、剩下的 `|` 仍是列分隔符，
  该行被切成 6 列：证据列整体右移、最后多出一个空列。
- **原因**：`md_cell_escape` 只把 `|` 写成 `\|`，没有先把单元格里原有的 `\` 转成 `\\`。
- **处置**：先转义反斜杠（`\` → `\\`）再转义竖线。理由里真会带反斜杠——被验收文件
  正文与 Windows 路径（`C:\a|b`）都会走到渲染层。规格 §7 同步写明转义次序。
- **验证**：`report/report_test.mbt` 的 `markdown_escapes_backslash_before_pipe`；
  端到端 `check temp/r16-bs.yaml --format markdown` 输出 `a\\\|b`（表格未拆列）。
  变异对照：去掉反斜杠分支 ⇒ report 1 条红。

### FIXED

修复于 2026-12-20（第十六轮）。锁：`report/report_test.mbt` 的 `markdown_escapes_backslash_before_pipe`。

## BUG-44 [2026-12-20] PATH 段带引号时 `command-exists` 假红：引号被当成文件名的一部分

- **现象**：Windows 上 PATH 首段写成 `"C:\…\bin dir"`（含空格目录的官方写法）时，
  `command-exists: fakecmd` 在程序确实位于该目录的情况下仍判「命令不存在或不可执行」。
- **原因**：`which_candidates` 只做 `trim`，拼接得到
  `"C:\…\bin dir"\fakecmd.exe` —— 两侧引号成了文件路径的一部分，`is_file` 为假，
  于是每个候选都落空。Windows 自己就允许（也会写出）带引号的 PATH 段。
- **处置**：新增 `strip_path_quotes`，只剥**成对且紧贴两端**的双引号，畸形段
  （`a"b`）原样保留、不猜用意；js 与 native 后端经同一 `which_candidates`，
  双后端口径仍然一致。规格 §4.6 同步补这段。
- **验证**：`exec/runtime_wbtest.mbt` 的 `which_candidates_strips_surrounding_quotes`
  （含 POSIX 式引号段、畸形段、`strip_path_quotes` 边界）；端到端把含空格目录
  加引号前置到 PATH 后，`check temp/r16-path.yaml` 由 fail 转 pass。
  变异对照：去掉 `strip_path_quotes` 调用 ⇒ exec 1 条红。

### FIXED

修复于 2026-12-20（第十六轮）。锁：`exec/runtime_wbtest.mbt` 的 `which_candidates_strips_surrounding_quotes`。




## BUG-45 [2026-12-29] metric 取值在文首孤立符号后中止扫描，假红「未找到数值」

- **现象**：metric 来源文件写 build - ok 换行 score: 42 时，check 判
  fail（observed=no-number，reason「指标来源中未找到数值」），文件里明明有 42。
- **原因**：first_number 扫描到非数值字符即 break 并只保留已收集片段——
  被文首孤立的 - / + / . 提前置 started=true 后立即断在后续非数字字符上，
  收缩解析失败直接返回 None，后续真正的数字再也没被扫到，与注释/规格
  「允许前后空白与其他字符」相反。
- **处置**：exec/executor.mbt 的 first_number 改为按候选片段逐段扫描：
  一段收缩解析失败（只有孤立符号）就跳过继续扫下一段，不吞掉后面的数值。
- **验证**：exec/runtime_wbtest.mbt 新增 first_number_skips_lone_symbols_before_number
  回归锁；修复后 CLI 端到端同一契约由 fail 转 pass（evidence_id=m@score=42）；
  js/native 全量测试 201/201，--deny-warn 与 moon fmt --check 全绿。

### FIXED

修复于 2026-12-29（T0r6 触发式巡检）。锁：exec/runtime_wbtest.mbt 的 first_number_skips_lone_symbols_before_number。

## BUG-46 [2026-12-29] BUG-45 账本条目混入控制字符（U+0008/U+000C）致词首字母丢失

- **现象**：BUG-45 条目里 `build` / `first_number` / `break` 等词首字母被吞
  （写成 `uild` / `irst_number` / `reak`），条目可读性受损。
- **原因**：写入 BUG-45 时把 `\b` / `\f` 当转义序列解释，落盘为退格/换页控制字符。
- **处置**：清除 `memory/bugs.md` 中的 U+0008 / U+000C 控制字符并恢复受损词句；
  复查全文件控制字符仅余 \n / \r。
- **验证**：纯文档修复（不需锁）；脚本扫全文件控制字符集为空。

### FIXED

修复于 2026-12-29（T0r7 巡检）。纯文档修复（不需锁）。
