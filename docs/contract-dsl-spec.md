# 契约 DSL 规格

> 状态：v0.1（2026-12-11 立项期）——本规格是**实现契约**，实现以本文为准。
> 变更本文即变更承诺：核心功能表与申报书第 5 项须同步（章程第九章：「与申报内容明显不符」不视为有效贡献）。

## 1. 设计约束（决定规格形状的三条）

| 约束 | 含义 | 规格后果 |
| --- | --- | --- |
| **只声明式** | 契约里不写任意脚本 | 没有 `script:` / `expr:` 字段；判据只能是四种枚举之一 + 固定参数 |
| **判定与执行分离** | 判定内核零 IO | DSL 解析产出数据结构；执行由 `exec` 包的 trait 注入 |
| **证据优先** | 无证据不判通过 | 契约可声明豁免，但豁免不等于通过；豁免项单独计数并带到期日 |

> **为什么不做脚本**：一旦契约能写任意代码，它就变成第二门语言——评审要读它、CI 要跑它、
> 出错信息没有边界。本项目刻意收窄表达力：宁可字段少，不做第二门语言。

## 2. 文件格式

两种等价格式，**语义完全一致**：

- `contract.yaml` — YAML 子集（经 `moonbit-community/yaml` 解析）
- `contract.json` — JSON

CLI 按扩展名选择解析器。YAML 子集的具体限制以该库为准（不支持锚点、多文档等），
契约书写须避开这些特性——**README 必须写明这一点**。

## 3. 顶层结构

```yaml
name: library-self-check        # 必填，契约名
criteria:                       # 必填，验收项列表（顺序即报告顺序）
  - id: build-js-clean          # 必填，全契约内唯一
    desc: js 后端编译零错误      # 必填，一句话描述
    kind: command               # 必填，command | file | http | metric
    severity: blocker           # 必填，blocker | major | minor
    owner: alice                # 选填，责任人
    expires: "2027-02-01"      # 选填，豁免到期日
    waiver_reason: "native 待支持"  # 选填，豁免理由
    spec:                       # 必填，判据参数（形状随 kind 变化）
      ...
```

### 3.1 字段表

| 字段 | 必填 | 取值 | 说明 |
| --- | --- | --- | --- |
| `name` | ✅ | 字符串 | 契约名，进报告标题 |
| `criteria` | ✅ | 列表 | 验收项列表，不得为空 |
| `criteria[].id` | ✅ | 字符串 | 全契约唯一；重复即解析失败 |
| `criteria[].desc` | ✅ | 字符串 | 一句话描述，不得为空 |
| `criteria[].kind` | ✅ | `command`/`file`/`http`/`metric`/`file-content`/`command-exists`/`json-path` | 判据种类 |
| `criteria[].severity` | ✅ | `blocker`/`major`/`minor` | 严重级别 |
| `criteria[].owner` | ⬜ | 字符串 | 责任人；豁免项与跳过项必填 |
| `criteria[].expires` | ⬜ | 日期字符串 | 豁免到期日 |
| `criteria[].waiver_reason` | ⬜ | 字符串 | 豁免理由 |
| `criteria[].skip` | ⬜ | 布尔 | 显式跳过本条（缺省 `false`）；约束见 §3.3 |
| `criteria[].spec` | ✅ | 映射 | 判据参数，形状随 `kind` 变化 |

### 3.2 豁免的语义约束

- `expires` 与 `waiver_reason` **必须成对出现**：只给其一即解析失败（避免无期限豁免）。
- 豁免项**必须给出 `owner`**：无主豁免到期没人销账、出事没人跟进；
  缺 owner 即解析失败（`validate` 同口径）。
- 豁免项的判定状态是 `waived`，**不计入 pass**，也不阻断整体结论。
- 豁免**到期后**的处理：到期判断属于执行器侧（需要当前日期），判定内核不读时钟。
  本月的实现范围是「记录并报告到期豁免」，**自动判红到期豁免列入第二阶段**——
  这与「判定内核不读时钟」是同一条纪律的两面。

> ⚠️ 上述第 3 条是本规格相对立项卡的一处**收窄**。立项卡场景二写的是「到期未销账的豁免
> 自动判红并点名」。实现时拆成两半：本月交付「豁免带到期日 + 到期清单可查」，
> 「自动判红」依赖日期注入，需在 W2 决定是否本月交付——若不交付，**必须同步改申报书第 5 项**。

### 3.3 显式跳过的语义约束（`skip`）

`skip: true` 表示「本条在当前环境**不适用**，不判也不执行」——与豁免是两件事：
豁免是「判据暂时不满足但先放行、到期销账」，跳过是「这条根本不需要在本环境上判」。

- 判定状态是 `skip`，**不计入 pass**、**不计入 waived**，单独进 `summary.skipped`；
  `coverage.judged` 计入（跳过是「已产生结论」，不是「未判定」）。
- **不执行**：跳过项的判据不会被跑（命令不被拉起、文件不被读取），因此**不产生证据**，
  证据链校验也不要求它提供证据——「跳过」不是「有证据的通过」。
- 链式约束（三条同时成立，缺一即解析失败，`validate` 同口径）：
  1. `skip: true` **必须给出 `owner`**：谁判定「本条不适用」要留名，否则跳过一个 blocker/major
     的判据就成了无人负责的隐形豁免；
  2. `skip: true` **不得与豁免字段混用**（`expires` / `waiver_reason` 任一非空即冲突）：
     报告里一条验收项只能有一个状态来源，不能靠分支顺序偷偷决定它算 skip 还是 waived；
  3. `skip: true` **不得用于 `severity: blocker`**：阻断门是交付门禁的最后一层，
     不允许被「自报不适用」绕过——确实要放行请走**带 owner 与到期日的豁免**。
- 字段值必须是**布尔**：`skip: "yes"` / `skip: 1` 一律解析失败。字符串形态在读取侧
  与「没写」难分，静默当 false 会让用户以为跳过了、实际判据照跑。
- 退出码不受影响：`skip` 既不计 pass 也不计 fail，因此不改变 `has_blocker`；
  `check` 的退出门槛仍是「有 blocker 失败 ⇒ 1」。
- JUnit 的 `<skipped />` 与 `testsuites/testsuite` 的 `skipped` 属性都包含跳过项
  （与豁免项同一口径，见 §7）。

## 4. 七类判据的 spec 形状

### 4.1 `kind: command`

```yaml
spec:
  command: ["moon", "test", "--target", "js"]   # argv 数组，不经 shell
  workdir: "."                                  # 工作目录，相对 CLI 进程当前目录
  expect_exit: 0                               # 期望退出码，默认 0
  stdout_contains: "failed: 0"                 # 期望 stdout 片段（可选）
  artifact: "_build/js/release/moon-acceptance.exe"  # 期望存在的产物（可选）
```

**规则**：
- `command` 必填且非空；**argv 数组形态，不经 shell**——避免 shell 注入与跨平台差异。
- 判定 = 退出码等于 `expect_exit` **且**（若给了 `stdout_contains`）stdout 含该片段
  **且**（若给了 `artifact`）该路径存在。
- 任一子条件不满足 ⇒ 该条 `fail`，`reason` 指明**具体哪一项**不满足（不写笼统的「命令失败」）。
- **相对路径（`workdir` / `artifact` 以及其它判据的 `path`）都相对 CLI 进程的当前工作目录解析**，
  不是相对契约文件所在目录——因此从仓根跑 `check examples/x.yaml` 时，契约里写 `README.md` 指的是仓根那份。

### 4.2 `kind: file`

```yaml
spec:
  path: "LICENSE"                # 目标文件路径，必填
  sha256: "..."                  # 期望哈希（可选）
  matches: "Apache License"      # 期望内容模式（可选）
```

**规则**：`path` 必填。判定 = 文件存在 **且**（若给了 `sha256`）哈希相等
**且**（若给了 `matches`）内容匹配该模式。三者可叠加。

### 4.3 `kind: http`

```yaml
spec:
  url: "http://127.0.0.1:18657/health"   # 端点，必填
  expect_status: 200                      # 期望状态码，默认 200
  expect_field: "status=ok"               # 期望字段，形如 name=value（可选）
```

**规则**：`url` 必填。判定 = 状态码相等 **且**（若给了 `expect_field`）响应体含该字段。

### 4.4 `kind: metric`

```yaml
spec:
  metric: "coverage_percent"    # 指标名，必填
  path: "examples/metrics/coverage.txt"  # 指标取值来源文件，必填
  compare: gte                  # gte | lte | eq，默认 gte
  threshold: 80.0               # 阈值，必填
```

**规则**：`metric` / `path` / `threshold` 必填，`compare` 缺省 `gte`。
**只有「没写 compare」才是缺省**：给了值但不是标量（映射 / 序列）在解析期报错——
`compare: {gte: true}` 若被静默当成缺省，用户写的比较方向就没生效，判定照着
另一个方向跑，报告里看不出任何异常。
判定 = 读到的指标值与阈值按 `compare` 比较成立。取值口径：从 `path` 指向的文本文件里
抽**第一个可解析的数值字面量**（例如 `version 1.2.3` 取 `1.2`，`1e5` 取 `100000`），
文件不可读、没有数值即判红并点名原因。**缺 `path` 在解析期就报错**——指标从哪读必须
写在契约里，不能留到运行期才发现「拿不到值」。
浮点比较用容差（`|a - b| <= 1e-9`），避免精度抖动导致同一输入两次判定不同——
**这是「判定结果逐字节可复现」判据在浮点上的落点**。
证据摘要（`summary`）与其他执行器同口径，按字符截断到 200——来源文件可能很大，
不截断就会把整段文件塞进 JSON / Markdown 报告。

### 4.5 `kind: file-content`

```yaml
spec:
  path: "README.md"              # 目标文件路径，必填
  contains: "moon-acceptance"    # 期望内容片段（可选）
  not_contains: "TODO"           # 禁止出现的内容片段（可选）
```

**规则**：`path` 必填；`contains` 与 `not_contains` **至少给出一个**（否则解析失败）。
判定 = 文件存在且可读 **且**（若给了 `contains`）内容含该片段
**且**（若给了 `not_contains`）内容不含该片段。与 `file` 判据的分工：`file` 管
「存在 / 哈希 / 模式」，`file-content` 管「必须有什么、绝不能有什么」。

### 4.6 `kind: command-exists`

```yaml
spec:
  program: "moon"                # 命令名或可执行路径，必填
```

**规则**：`program` 必填。判定 = 该命令可被解析到**一个文件**（原样路径是文件，
或在 PATH 中逐目录查到文件）。**只检查存在性，不执行该命令**。
**目录不算命令**：同名目录（如仓根有个叫 `moon` 的目录）此前被当成命中——
`path_exists` 对目录同样为真，于是「命令存在」被一份目录名满足，报告给出
`found=<目录>` 的假证据。现在候选必须通过 `is_file` 检查；目录一律跳过，
继续沿 PATH 找下一个候选。可执行位**不校验**（Windows 没有该概念，跨平台口径无法统一），
本判据只保证「解析得到一个文件」。
双后端共用同一套候选拼接规则：Windows 依次尝试原样名与 `.exe` / `.cmd` / `.bat` / `.com`，
其他平台只按原样名查找；PATH 中的空段（连续分隔符）跳过——空目录会被解释成当前目录，
属于 PATH 语义污染，不算命中。**PATH 段两侧的成对双引号先剥掉**：Windows 允许
`"C:\Program Files\tool"` 这种写法（路径含空格时的官方形态，系统自己也会写），
不去引号时拼接结果 `"C:\Program Files\tool"\moon.exe` 里的引号成了文件名的一部分，
装在带空格目录里的命令被判成「不存在」——假红。只剥成对且紧贴两端的引号，
畸形段（`a"b`）原样保留。因此 `command-exists: moon` 在 `js` 与 `native` 上结论一致。

### 4.7 `kind: json-path`

```yaml
spec:
  path: "report.json"            # JSON 文件路径，必填
  json_path: "summary.passed"    # 点分路径，必填
  expect_value: "3"              # 期望的 JSON 标量值，必填
```

**规则**：三个字段都必填。`json_path` 支持点分路径与数组下标段
（如 `verdicts.0.status`，`$` 前缀可省略）。判定 = 解析 JSON **且**路径可达
**且**路径值是标量 **且**其文本等于 `expect_value`。路径断链、源非法 JSON、值非标量
一律判红并点名具体原因（不静默当 null）。

## 5. 解析失败的口径（fail-closed）

**不静默跳过、不静默降级**。任何以下情形一律解析失败并报出**行号**：

| 情形 | 错误信息形态 |
| --- | --- |
| YAML/JSON 语法错误 | `第 N 行：<原文错误>` |
| 顶层缺 `name` / `criteria` | `第 N 行：缺少必填字段 name` |
| `criteria[].id` 重复 | `第 N 行：验收项 id 重复：<id>` |
| `criteria[].id` 留空（`id:`） | `第 N 行：验收项 id 不得为空` |
| `criteria[].desc` 留空（`desc:`） | `第 N 行：验收项 <id> 的 desc 不得为空` |
| `kind` 留空（`kind:`） | `第 N 行：验收项 <id> 的 kind 不得为空` |
| `severity` 留空（`severity:`） | `第 N 行：验收项 <id> 的 severity 不得为空` |
| `kind` 未知 | `第 N 行：未知判据种类：<name>` |
| `severity` 未知 | `第 N 行：未知严重级别：<name>` |
| `expires` 与 `waiver_reason` 只给其一 | `第 N 行：豁免必须同时给出 expires 与 waiver_reason` |
| 豁免项缺 `owner` | `第 N 行：豁免项必须给出 owner（到期由谁销账）` |
| `skip` 给了非布尔值 | `第 N 行：验收项 <id> 的 skip 必须是布尔值` |
| `skip: true` 缺 `owner` | `第 N 行：验收项 <id> 的 skip 必须给出 owner（谁判定本条不适用）` |
| `skip: true` 与豁免混用 | `第 N 行：验收项 <id> 的 skip 与豁免不能同时给出` |
| `skip: true` 用在 `severity: blocker` | `第 N 行：blocker 验收项不允许 skip（阻断门不能自报跳过，请用带 owner 的豁免）` |
| `kind: command` 但 `command` 为空 | `第 N 行：command 判据必须给出 command` |
| `kind: file` 但缺 `path` | `第 N 行：file 判据必须给出 path` |
| `kind: http` 但缺 `url` | `第 N 行：http 判据必须给出 url` |
| `kind: metric` 缺字段 | `第 N 行：metric 判据必须给出 metric / path / threshold` |
| `kind: file-content` 缺 `path` 或缺内容断言 | `第 N 行：file-content 判据必须给出 path` / `…必须给出 contains 或 not_contains` |
| `kind: command-exists` 缺 `program` | `第 N 行：command-exists 判据必须给出 program` |
| `kind: json-path` 缺 `path` / `json_path` / `expect_value` | `第 N 行：json-path 判据必须给出 <字段>` |
| 顶层 / 验收项 / `spec` 出现未知字段 | `第 N 行：顶层未知字段：<k>` / `第 N 行：验收项未知字段：<k>` / `第 N 行：验收项 <id> 的 spec 有未知字段：<k>` |
| 可选字符串字段给了映射 / 序列 | `第 N 行：验收项 <id> 的 <字段> 必须是标量` |
| `kind: metric` 的 `compare` 给了映射 / 序列 | `第 N 行：验收项 <id> 的 compare 必须是标量` |

**UTF-8 BOM 属于输入兼容，不是错误**：Windows 编辑器常默认写 BOM，解析入口先剥掉
开头的 U+FEFF 再解析。不剥时 YAML 会把第一个键读成 `\uFEFFname`，报「顶层未知字段：name」
——指向一个看起来完全正确的字段，维护者猜不到是编码问题。

**未知字段必须报错**：字段名拼错与「字段没写」在读取侧看起来完全一样——
`sha256x` 会被读成「没给 sha256」，于是判据从「哈希必须匹配」悄悄降级成
「文件存在即过」，报告仍然说 pass。三层各有一张已知字段表（顶层
`name`/`criteria`；验收项 `id`/`desc`/`severity`/`kind`/`spec`/`owner`/`expires`/
`waiver_reason`；`spec` 按判据种类见 §4），不在表内即失败——不做静默忽略。

**非标量可选字段同样必须报错**：`sha256: [abc]` / `matches: {pattern: x}` 在读取侧
若被当成「没给」，`sha256` / `matches` 就从约束悄悄降级成空串——「哈希必须匹配」
变成「文件存在即过」，报告仍然 pass。这与字段名拼错是同一类假 GREEN，因此
`owner` / `expires` / `waiver_reason` / `workdir` / `stdout_contains` / `artifact` /
`sha256` / `matches` / `expect_field` / metric `path` / `contains` / `not_contains`
只接受标量；映射或序列一律解析失败。`compare` 同理：它是枚举字段而非可选字符串，
但「给了非标量」与「没给」在读取侧同样难分——旧实现把非标量落回缺省 `gte`，
比较方向被悄悄换掉，因此同样 fail-closed（只有**没写** `compare` 才是缺省）。

**行号是硬要求**：契约是要被人维护的，报不出行号的错误等于让维护者自己找。
**「值留空」与「值不认识」是两类错误**：`kind:` / `severity:` 留空若落到「未知判据种类：」，
错误里既没有验收项、也没有值——维护者分不出是自己漏填还是拼错。因此空值单独报
「不得为空」，与「未知判据种类：<name>」分开。行号口径统一指向该验收项的 `id` 行
（`id:` 本身留空时指向 `id:` 那一行）。

**第二道门 `contract.validate`**：解析层之外，手工构造的 `Contract`（测试、其它包）
还要过同一组结构不变量——id 唯一、必填字段非空、判据必填参数齐全，**豁免字段同样
必须成对给出**（`expires` 与 `waiver_reason` 只给其一即违约），且**豁免项必须给出 `owner`**、
**metric 判据必须给出 `path`**。解析能做而 `validate` 不做，等于给绕过解析层留后门。

## 6. 判定规则（判定内核，与解析层无关）

| 情况 | 判定状态 | 理由 |
| --- | --- | --- |
| 判据满足且有证据 | `pass` | 「判据满足且有证据」 |
| 判据满足但**无证据** | `fail` | 「判据满足但缺少证据记录」 |
| 判据不满足 | `fail` | 执行结果的具体 `reason` |
| 未产生执行结果 | `fail` | 「未产生执行结果：无证据不判通过」 |
| 契约登记豁免 | `waived` | `waiver_reason` |
| 契约显式跳过 | `skip` | 「契约显式跳过」 |

**阻断规则**：存在 `severity: blocker` 的 `fail` ⇒ 整体 `has_blocker = true`。
`skip` / `waived` 都不是 `fail`，因此不触发阻断；但 **blocker 不允许 `skip`**（§3.3），
想放行阻断项只能走带 owner 的豁免——这样「门禁被放过」永远有一个署名的责任人在账上。

**可复现性**：判定内核不读时钟、不取随机数、不做 IO。同一份契约 + 同一份证据输入
⇒ 逐条 `status` 与 `evidence_id` 完全相同。

### 6.1 证据溯源链（契约名 → 验收项 → 判据 → 证据 id）

每条证据记录必须携带完整溯源字段，缺一即视为断链：

| 环节 | 字段 | 约束 |
| --- | --- | --- |
| 契约名 | `contract_name` | 非空，且等于产生该证据的契约 `name` |
| 验收项 | `criterion_id` | 必须存在于该契约的 `criteria` 中 |
| 判据 | `kind` | 必须与对应验收项的 `spec.kind` 一致 |
| 证据 id | `id` | 全证据集合内唯一；重复追加即报错（只写不删 + 不覆盖）；且必须等于判定会引用的 `<criterion_id>@<observed>` |

`EvidenceStore::verify_chain` 对上述四条做闭环校验，返回全部断链问题（一次报清）。
**「同一条验收项下有一条证据」不算闭环**：判定的 `evidence_id` 是
`<criterion_id>@<observed>`，若 store 里只有同 id 前缀但内容对不上的历史记录，
链条仍判断——否则判定与证据各说各话，报告却显示「链条闭合」。
**id 与 `criterion_id` 的绑定也单独校验**：每条记录的 `id` 必须以自己的
`criterion_id + "@"` 开头。旧实现只查「验收项存在」「判据种类一致」两关，
一条 `id: stray-1` 却挂在 `criterion_id: c1` 上的记录两关全过、链条读作闭合，
而按 id 回查根本找不回 c1 的观察值——溯源链在 id 这一环断掉却没有任何痕迹。
`EvidenceStore` 不提供删除接口，`append_unique` 拒绝重复 id——「只写不删」由
接口形状保证，而不是靠调用方自觉。**载入路径同口径**：`EvidenceStore::from_json`
遇到重复 id 直接报错，不静默保留两条（否则 `get` 只命中第一条，等于用新证据覆盖旧证据）。

**CLI 接线**：`check` 在输出判定报告与覆盖率明细后调用 `verify_chain`。断链即逐条
点名（`证据链断链 N 处：` + 每条一行）并以退出码 **4** 结束，且**不产出 Omega 语料**——
链条断了就无法回溯到原始观察值，此时任何 `pass` 都不成立。
**被 `skip` 的验收项不执行、因而没有执行结果**：`verify_chain` 只在「有执行结果」时
要求对应证据，跳过项因此不构成断链——它本来就没有可回溯的观察值。

### 6.2 覆盖率口径

`coverage` 同时给出三个数，缺一不可：

- `total`：契约验收项总数；
- `judged`：已产生判定结论的条数（正常等于 `total`；**`skip` 计入**——跳过是结论，不是未判定）；
- `waived`：已登记豁免的条数（豁免不是 pass，也不是未判定；**`skip` 不计入**，它有自己的
  `summary.skipped` 计数）。

## 7. 报告的三种格式

同一份 `RunResult` 渲染，不重复计算任何判定。

| 格式 | 消费方 | 要点 |
| --- | --- | --- |
| JSON | 机器 | 顶层含 `contract` / `verdicts[]` / `chain_problems[]` / `summary` / `coverage`（`total` / `judged` / `waived`） |
| Markdown | 人读 | 表格：验收项 / 结论 / 级别 / 理由 / 证据；末尾汇总与覆盖率明细（判定数 / 总数 / 豁免数） |
| JUnit XML | CI | `testsuites` → `testsuite` → `testcase`；`fail` → `<failure>`，`skip`/`waived` → `<skipped>`；两层都带 `tests` / `failures` / `skipped`（`skipped` = skip + waived，单个 suite 的消费者与总计数一致） |

**一致性判据**：同一份结果，三份报告的验收项条数必须相等。

**字符串转义**：`reason` / `id` / `evidence_id` / 契约名来自契约与执行结果，可能含引号、
反斜杠、换行（理由会带文件正文与期望值）。JSON 报告一律按 JSON 规则转义，JUnit 的
`name` / `classname` / `message` 属性一律按 XML 规则转义——不转义就产出半截文档，
解析器当场失败，CI 反而读不到任何判定结论。

**JUnit 的控制字符只能丢弃**：XML 1.0 不允许 < 0x20 的控制字符，连 `&#27;` 这样的
字符引用都非法（`\t` / `\n` / `\r` 除外，走 `&#9;` / `&#10;` / `&#13;`）。而理由里真会带
它们——`json-path` 的实际值来自被验收的 JSON 文件，文件里一个 ANSI ESC(0x1B) 或 NUL
就让整份 JUnit 不可解析（实测 `XmlDocument` 报「0x1B 是无效的字符」）。渲染层因此
**丢弃**这些字符、保留可读部分，而不是「转义」成另一个非法形状。

**Markdown 表格单元格同样要转义**：理由里的 `|` 是列分隔符，换行会把表格行拦腰截断，
一条验收项会被拆成多行伪表格。渲染层因此把 `|` 写成 `\|`、换行写成 `<br>`（回车丢弃），
保证「每条验收项恰好占一行表格」。**反斜杠必须先于竖线转义**（`\` → `\\`）：单元格里
原本的 `a\|b` 若只转竖线会得到 `a\\|b`，CommonMark 把 `\\` 读成字面反斜杠、剩下那个 `|`
仍是列分隔符——该行多切一列、后续列整体右移（证据列被挤空）。理由里真会带反斜杠：
被验收文件的正文与 Windows 路径（`C:\a|b`）都会走到这里。JSON 侧的转义覆盖**全部 < 0x20 控制字符**：`\b` / `\f`
用短转义，其余（含命令输出里的 ANSI ESC `0x1B`、NUL）统一编码成 `\u00XX`——它们和换行
一样会让文档变成非法 JSON，而理由是判据现场的唯一痕迹，证据则是只写不删的留存数据。

**`chain_problems`（证据链断链明细进机器可读面）**：数组，空表示链条闭合；有断链则逐条点名
（每条已转义）。链断时进程退出码仍是 4，但机器侧不必再靠 stderr 拼凑原因。

**覆盖率报告（Markdown）**：`check` 在判定报告之后输出一段固定形状的覆盖率明细，
便于 CI 日志直接摘取：

```markdown
## 覆盖率

| 指标 | 数值 |
| --- | --- |
| 判定数 | 5 |
| 总数 | 5 |
| 豁免数 | 1 |
```

**不重复追加**：Markdown 报告正文已含同形状的 `## 覆盖率` 小节，CLI 不再重复输出第二份；
`--format json/junit/xml` 时该明细作为诊断信息走 **stderr**（见 §8「输出分流」）。

## 8. CLI 契约

| 子命令 | 输入 | 输出 | 退出码 |
| --- | --- | --- | --- |
| `check <contract>` | 契约文件路径 | 判定结论 + 三格式报告（按 `--format` 选，默认 JSON） | 有 `blocker` 失败 ⇒ 1；证据链断链 ⇒ 4；契约/参数错误 ⇒ 3；否则 0 |
| `explain <id>` | 契约文件路径 + 验收项 id | 该条判定的理由与证据全文 | id 不存在 ⇒ 2；契约/参数错误 ⇒ 3 |
| `coverage` | 契约文件路径 | 验收项覆盖率（已判定 / 总数 / 豁免数） | 契约/参数错误 ⇒ 3；否则 0 |
| `help` / `--help` / `-h` | 无 | 用法全文（子命令形状 + 退出码表） | 恒 0 |

**帮助是一个出口，不是参数错误**：`--help` 此前落进「缺少子命令」并以退出码 3 结束，
想查用法的人拿到的是一条错误，且没有任何线索指向用法在哪。现在：
- `--help` / `-h` **任何位置**都成立（`check --help` 也出用法），且**优先于其余参数校验**
  ——帮助请求不该因为别的参数拼错而报错；
- 裸词 `help` 只在**首位置参数**（子命令槽位）成立：否则 `check help`（契约文件恰好叫
  `help`）会被悄悄改成打印用法，用户以为跑了契约、实际什么都没跑；
- 帮助写 **stdout**、退出码 0；无参数调用仍是退出码 3 的「缺少子命令」，但错误文案补上
  「（用 --help 查看用法）」，给出出路而不是死胡同。

**参数校验（fail-closed）**：`--format` 取值只接受 `json` / `markdown` / `md` / `junit` /
`xml`，缺值或未知值 ⇒ 退出码 3；任何以 `--` 开头但不在已知旗标集合（`--format` /
`--emit-omega`）内的参数 ⇒ 退出码 3。不做静默忽略、不静默回落默认格式。

**同一旗标只允许出现一次**：`--format json --format markdown` ⇒ 退出码 3 并点名
「重复旗标：--format」。只有一个能生效，另一个被静默丢弃时，用户看到的输出与参数表不一致
——与「未知旗标报错」同一口径。

**旗标与位置参数顺序无关**：`check --format markdown c.yaml` 与
`check c.yaml --format markdown` 必须解析成同一条命令。位置参数由「非旗标 token」
顺序抽取（旗标取值不计入），因此旗标写在契约路径之前也能正确取到路径。

**入口只剥运行时前缀，不按子命令截断**：js 后端是 `node <cli.js> <用户参数…>`、
native 是 `<exe> <用户参数…>`，两段前缀之外的用户参数**原样**交给参数解析。
此前从「第一个已知子命令」开始取参数，造成两个真实缺陷：子命令之前的旗标被静默丢弃
（`--format markdown check c.yaml` 实际仍输出 JSON），拼错的子命令退化成
「缺少子命令」而不是「未知子命令：<name>」。

**位置参数也必须恰好匹配**：`check` 期望 1 个（契约路径）、`explain` 期望 2 个（契约 + 验收项 id）、
`coverage` 期望 1 个；多给的位置参数 ⇒ 退出码 3 并点名实际个数。旗标取值与
`--emit-omega` 的可选输出路径不计入位置参数。此前 `check a.yaml b.yaml` 只跑第一份、
第二份被静默丢掉——用户以为两份都跑了，这是最危险的一种「假成功」。

**输出分流（机器可读格式的 stdout 只放报告正文）**：`--format json` / `junit` / `xml` 时，
以下辅助信息一律写 **stderr**——证据条数行、覆盖率明细、证据链断链报告、Omega 落盘提示；
stdout 只保留报告正文，因此 `check … --format junit > report.xml` 得到的是合法 XML。
`markdown` / `md` 是给人读的，辅助信息仍留在 stdout。

**运行前的错误同样分流**：参数非法、契约文件读不到、契约校验不通过、证据写入失败时，
若格式已解析为机器可读，错误信息走 stderr，stdout 保持**零字节**——CI 因此能用
「stdout 非空」区分「报告产出了」与「参数/契约错了」，不必靠中文错误行猜测。
「参数非法」**包括参数解析本身失败**（缺少子命令、未知子命令、位置参数不足）：
这类错误发生在格式解析之后的同一套分流里（未给 `--format` 时默认 `json`，同样走
stderr；格式值本身非法时无法判定目标流，按人读处理）。

**旗标按子命令划分**（`--` 旗标即使全局已知，用在该子命令上也是错误）：

| 子命令 | 允许的 `--` 旗标 |
| --- | --- |
| `check` | `--format`、`--emit-omega` |
| `explain` | 无 |
| `coverage` | 无 |

给 `explain` / `coverage` 传 `--format` 会以退出码 3 报「该子命令不接受旗标：--format」——
否则用户以为格式生效了，实际输出仍是固定形态。

**契约结构校验对三个子命令一致**：`explain` / `coverage` 与 `check` 一样先跑
`contract.validate`，违规时打印**全部**问题并以退出码 3 结束；不存在「
`check` 判红但 `coverage` 仍给出覆盖率」的口径分裂。

**`--emit-omega`（`check` 的可选旗标）**：把本次判定渲染成 Omega json 语料形态
（schema `omega-corpus/v0.1`，每条 assertion 带 `trace` = 契约名 / 验收项 id / 证据 id，
顶层 `generated_from` 记录契约文件来源）。给路径时**追加一行**到该文件——
**只写不删，绝不截断既有语料**；不给路径时输出到 stdout。
**追加保证是一整行**：既有内容末行没有换行时，先补一个换行再写新记录——
直接拼会得到 `{"prev":1}{"schema":…}` 这种两个对象黏在同一行的文件，整份 JSONL
从此两行都读不回来（语料可能由别的工具或人手写过，末尾有没有换行不能假定）。

**但与输出分流互斥**：`--format json|junit|xml`（json 是默认格式）下 `--emit-omega`
**必须给出输出路径**，否则退出码 3 并在 stderr 点名。理由同上——语料再打到 stdout，
重定向得到的仍是「报告正文 + 一行语料」的两截文档。该校验发生在**跑契约之前**，
因此失败时 stdout 一个字节都不写（错误信息自己不能把 stdout 弄脏）。
`--format markdown` 时允许省略路径（人读输出，语料接在报告末尾）。语料语义见
`docs/competition/omega-integration-mapping.md`。

**退出码是契约的一部分**：CI 靠它决定门禁红绿，不能改语义。

## 9. 明确不做

- ❌ 契约里不写任意脚本（不做第二门语言）
- ❌ 不做证据签名、Merkle 根、审计哈希链（该层已有项目覆盖）
- ❌ 不做 CI 编排器（只判什么，不跑什么）
- ❌ 不做测试框架、不做代码覆盖率统计
- ❌ 不做属性测试生成器
- ❌ 不做 LLM 评测
- ❌ 不接数据库、不做分布式调度、不做任务编排
- ❌ 不做多契约继承 / 分组（第二阶段候选）
- ❌ 不做自动判红到期豁免（依赖日期注入，本月实现范围见 §3.2 的收窄说明）

---

*本规格依据 `plans/meta/moon-acceptance-delivery-gate.yaml` 的元计划撰写。
元计划的 acceptance 与本规格的判定规则必须保持一致——不一致时以元计划为准，
并回头修正规格。*
