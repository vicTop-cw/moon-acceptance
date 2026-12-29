# moon-acceptance

**MoonBit Acceptance —— 交付验收契约与证据判定引擎**

把「这件事算不算做完」从人工看 diff 后口头确认，变成一份可执行的契约 + 一份可回查的判定。

---

## 是什么

一个团队的交付验收通常是一句自然语言：*「测试全绿、文档更新、示例能跑」*。
这句话没法机器执行，只能由人读一遍 diff 再口头确认——判据随人变、结论不留痕、判错了没法回查。

moon-acceptance 把这类描述写成**声明式验收契约**：一份 YAML/JSON 列出「什么算完成」，
引擎跑证据、下判定、留证据记录、算验收项覆盖。它不发明验收方法论，只把已有的验收描述变成
可执行、可复现、可审计的判定。

## 快速上手

```bash
# 1) 引入判定内核（作为库使用）
moon add vicTop-cw/moon-acceptance

# 2) 用 CLI 跑一份契约
moon run cli --target js -- check examples/library-self-check.yaml --format markdown

# 3) 看单条验收项的判定理由与证据
moon run cli --target js -- explain examples/library-self-check.yaml has-readme
```

> 以上命令均可直接跑通；`moon run cli --target js -- --help` 输出用法全文。
> 退出码遵循 `docs/contract-dsl-spec.md` §8
> （0 通过 / 1 有 blocker 失败 / 2 验收项 id 不存在 / 3 契约或参数非法 / 4 证据链断裂）。

## 示例

`examples/` 下 5 份契约均可单命令跑通（以下为 2026-12-29 当次实跑读数）：

| 示例 | 命令 | 当次读数 |
| --- | --- | --- |
| `library-self-check.yaml` | `moon run cli --target js -- check examples/library-self-check.yaml --format markdown` | 5 pass / 0 fail，exit 0 |
| `extended-checks.yaml` | `moon run cli --target js -- check examples/extended-checks.yaml --format json` | 3 pass / 0 fail，exit 0 |
| `failing-gate.yaml` | `moon run cli --target js -- check examples/failing-gate.yaml --format json` | 1 fail（blocker），exit 1（预期失败演示） |
| `skip-partial.yaml` | `moon run cli --target js -- check examples/skip-partial.yaml --format json` | 1 pass / 1 skip，exit 0 |
| `waiver-allow.yaml` | `moon run cli --target js -- check examples/waiver-allow.yaml --format json` | pass + waiver，exit 0 |

示例内容不含真实凭据；`examples/metrics/` 为示例输入夹具。

## 能力全景

| 能力 | 状态 | 说明 |
| --- | --- | --- |
| 判定内核（纯函数） | ✅ 已实现 | `contract + 证据 → 判定`；零 IO、零网络、零全局态 |
| 契约 DSL 解析 | ✅ 已实现 | 文本 → `core.Contract`；未知值即报错，一次报清全部违规 |
| 执行器（七类判据） | ✅ 已实现 | file / content / command / command-exists / http / metric / json-path；唯一的 IO 面 |
| 证据模型 | ✅ 已实现 | 只写不删 + id 唯一 + 溯源链（契约 → 验收项 → 判据 → 证据） |
| 报告三格式 | ✅ 已实现 | JSON / Markdown / JUnit XML，另可输出 Omega 语料 |
| CLI 三子命令 | ✅ 已实现 | `check` / `explain` / `coverage`，另带 `help` / `--help` / `-h` 用法出口；旗标与位置参数均 fail-closed |
| 示例 | ✅ 已实现 | 5 份可运行契约（含失败门禁、豁免与显式跳过样例） |
| 零警告门 | ✅ 已实现 | `moon check --deny-warn` 通过（CI 同口径） |
| 机器可读输出 | ✅ 已实现 | `--format json/junit/xml` 时 stdout 只有报告正文，诊断走 stderr |

## 环境要求

| 项 | 要求 |
| --- | --- |
| MoonBit 工具链 | `moon 0.1.20261218`（moonc rc3，见 `toolchain.json`）或更新 |
| 后端 | `js` 与 `native` 双后端均需通过 |
| 依赖 | 仅适配层用 `moonbitlang/x`、`moonbit-community/yaml`；**core 包零第三方依赖** |

## 架构

```
contract/   DSL 解析层（文本 → core.Contract）    —— 适配层，可用第三方库
    ↓
core/       判定内核（纯函数，零 IO）              —— 零第三方依赖，双后端可编
    ↑                    ↑
exec/       执行器（七类判据，唯一的 IO 面）      evidence/  证据模型（只写不删 + 溯源链）
                         ↓
report/     报告三格式（同一份判定结果，不重复计算）
```

**判定与执行分离**是本项目的主设计：判定内核不读时钟、不取随机数、不做 IO，
因此判定逻辑能被穷举测试，执行逻辑可独立替换。这是它能被 fist-mbt 当包级依赖
（而非进程调用）吃掉的前提。

## 当前状态

**自主迭代第十六轮（2026-12-20）**。已完成：仓骨架、包分层、判定内核、契约 DSL 解析、
七类判据执行器、证据模型与溯源链、三格式报告、CLI 三子命令（`check` 支持 `--emit-omega`
输出 Omega 语料）、示例契约、CI 门禁（`.github/workflows/stable_check.yml`：check / fmt /
双后端测试）。前几轮已收口：CLI 参数位置无关、重复旗标 fail-closed、运行前错误按格式分流、
`command-exists` 双后端同源、Markdown 表格转义、JSON 转义补全 `\b`/`\f`、解析层未知字段
fail-closed、JSON 控制字符全量转义、证据摘要按字符截断、豁免 owner 与 metric path 必填、
证据链按判定 `evidence_id` 校验、数值抽取加固、BOM 输入兼容、CLI 入口只剥运行时前缀、
可选字段给非标量即解析失败、参数解析失败按格式分流、`compare` 非标量 fail-closed、
JUnit 丢弃 XML 非法控制字符、证据 id 绑定校验、契约 `skip` 全链落地、
`command-exists` 目录误判修复、CLI 帮助出口、解析层空值 fail-closed。
本轮推进：**Omega 语料追加补行分隔**（既有语料末行无换行时，旧实现把新记录黏在
上一行——`{"prev":1}{"schema":…}`，整份 JSONL 两行都读不回来）；
**Markdown 单元格先转义反斜杠**（`a\|b` 旧实现产出 `a\\|b`，CommonMark 把 `\\` 读成
字面反斜杠、`|` 仍是列分隔符，该行多切一列、证据列被挤空）；
**PATH 成对双引号先剥**（Windows 允许 `"C:\Program Files\tool"`，不去引号时候选里的
引号成了文件名一部分，装在带空格目录里的命令被 `command-exists` 判成「不存在」）。
判定内核与执行器在 `js` 与 `native` 双后端下测试全绿（2026-12-29 当次实跑 201/201，取数口径：`moon test` 汇总行）。

未完成：`moon publish`；native 的 `command` / `http` 判据仍未接线（显式 fail-closed）；
`command-exists` 不校验可执行位（Windows 无该概念，跨平台口径无法统一）。

## 已知边界

| 边界 | 说明 |
| --- | --- |
| 契约只支持声明式 | 没有脚本字段；判据只能是七类枚举之一。刻意不做第二门语言 |
| 不做证据签名 | 不引入 Merkle 根、签名、审计哈希链——该层已有项目覆盖（`starlittle/MoonEvidence`、`moonbit-evidence-bundle`） |
| 判定内核不读时钟 | 因此「到期豁免自动判红」不在本月实现范围（见 `docs/contract-dsl-spec.md` §3.2） |
| YAML 为子集 | 经 `moonbit-community/yaml` 解析，不支持锚点、多文档等特性 |
| 饱和度模块不在本期 | 列第二阶段 roadmap，不进本月核心功能表（见 `docs/contract-dsl-spec.md` §9 与 AGENTS.md「范围纪律」） |

## 文档

| 文档 | 用途 |
| --- | --- |
| `docs/contract-dsl-spec.md` | 契约 DSL 规格与判定规则（实现契约） |
| `docs/competition/omega-integration-mapping.md` | 验收项与 fist-mbt `omega_spec` 的语义映射草案 |
| `plans/meta/moon-acceptance-delivery-gate.yaml` | 元计划目标（验收条目逐条可判定） |
| `AGENTS.md` | 协作纪律与工具面 |
| `CHANGELOG.md` | 每版一条，含验证证据与遗留风险 |

> 立项卡 / 申报书 / 申报前自查三份材料目前不在本仓内（见 `memory/bugs.md` BUG-7），
> 需要时向项目负责人索取，README 不再指向仓内不存在的路径。

## 许可证

Apache-2.0。与 fist-mbt / mcp-watcher / vsql-mbt 保持一致。

移植或参考的第三方实现及其许可证，随引入处就近标注（如 `exec/` 使用的
`moonbitlang/x`、`contract/` 使用的 `moonbit-community/yaml`）。
