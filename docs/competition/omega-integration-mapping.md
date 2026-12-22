# Omega 集成准备：验收契约 schema ↔ fist-mbt omega_spec 映射草案

> 状态：**映射草案（语义对齐文档）**——只定义两套契约的语义对应与数据交换面，
> 不写主仓代码。落地时按本草案在 fist-mbt 侧新增 omega 语料导入路径。

## 1. 两侧定位

| | moon-acceptance（本仓） | fist-mbt Omega 体系 |
| --- | --- | --- |
| 判定对象 | 单仓交付验收：「什么算完成」 | 任务级强验证：Omega spec 的满足性 |
| 契约载体 | YAML/JSON 验收契约 + 证据记录 | omega_spec（结构化强验证 spec） |
| 判定内核 | 纯函数 `contract + 证据 → 判定` | omega_verify（spec 满足性判定） |
| 语料形态 | 证据记录（只写不删） | Omega json 语料 |

## 2. 语义映射（草案）

### 2.1 概念对应

| moon-acceptance 概念 | Omega 侧对应 | 语义差 |
| --- | --- | --- |
| 验收项（check item） | omega_spec 的 assertion | 粒度对齐：一个 Omega 任务的多条 assertion 可映射多条验收项 |
| 证据（evidence） | 判定输入语料 | moon-acceptance 侧证据记录即 Omega 判定输入的**子集**（exit/exists/coverage 三类） |
| 覆盖率（coverage） | spec 覆盖报告 | 口径同源：判定数 / 总数 |
| waiver（豁免） | 显式放宽记录 | 两侧同为「只写不删」语义 |

### 2.2 数据交换面

```
fist-mbt 任务（MoonBit 仓）                    moon-acceptance 契约（本仓）
┌────────────────────────┐                   ┌──────────────────────────┐
│ omega_spec（任务级）    │ ── 语义提取 ──▶  │ 验收契约 yaml             │
│  · assertion 列表      │  （fist-mbt 侧    │  · items: has-* /        │
│  · 满足性判据          │   Omega 语料生成）│    toolchain-runs / …    │
└────────────────────────┘                   └────────┬─────────────────┘
                                                      │ moon run cli -- check
                                                      ▼
                                             ┌────────────────────────┐
                                             │ 判定 + 证据记录          │
                                             └────────┬───────────────┘
                                                      │ 语料回灌（只写）
                                                      ▼
                                             fist-mbt Omega json 语料库
```

- **正向（Omega → 契约）**：fist-mbt 发布任务时把 omega_spec 的 assertion 提取为
  验收契约 items（本仓 `plans/meta/*.yaml` 已同源 schema，零转换成本）。
- **反向（证据 → 语料）**：`moon run cli -- check` 产出的判定 + 证据记录按
  「只写不删」语义回灌 Omega json 语料库，成为该任务 omega_verify 的输入语料。

### 2.3 语义约束（防止语料漂移）

1. 契约 items 必须能追溯到 omega_spec 的具体 assertion（无溯源不出语料）。
2. 证据记录只增不改——Omega 语料库同样只写不删。
3. waiver 两侧语义一致：显式放宽 + 理由留痕，禁止隐式跳过。

## 3. 落地排期

| 步骤 | 内容 | 归属 | 状态 |
| --- | --- | --- | --- |
| 1 | Omega json 语料 schema 草案（引用本草案映射表） | fist-mbt 主仓 | **方案已定（§3.2）**，待主仓落地 |
| 2 | omega_verify 读入 moon-acceptance 证据记录的导入路径 | fist-mbt 主仓 | **方案已定（§3.3）**，待主仓落地 |
| 3 | 本仓 CLI 增 `--emit-omega` 输出 Omega json 语料形态 | moon-acceptance | **已完成（§3.1）+ P1 验证测试 2 例** |

### 3.1 步骤 3 落地说明（本仓已完成）

`check <contract> --emit-omega [path]` 输出 schema `omega-corpus/v0.1` 的语料：

- 每条 assertion 带 `trace`（契约名 / 验收项 id / 证据 id）——**无溯源不出语料**；
- 顶层 `generated_from` 记录契约文件来源，`source` 固定 `moon-acceptance`；
- 给 `path` 时以**追加一行**方式落盘，**只写不删**；不给 `path` 输出到 stdout。

与 §2.3 三条语义约束的对应：① 由 `trace` 保证可追溯；② 追加写保证只增不改；
③ `status=waived` 的 assertion 携带 `reason`，不出现隐式跳过。

### 3.2 步骤 1 方案：fist-mbt 侧 omega 语料 schema（待主仓落地）

**字段对表实测结论（2026-12-22）**：fist-mbt 的 `SpecRecord`（src/store/store_specs.mbt）
字段为 `id / task_id / spec_type / content / status / created_at / updated_at`——
`content` 是**自由文本**（omega_spec_create 把 author 前缀 + content 拼接后存入），
**不是结构化 assertion 列表**。因此 omega 语料导入主仓有两条路：

- **路 A（推荐，零主仓结构改动）**：把本仓整份 `omega-corpus/v0.1` 语料（单行 JSON）
  作为 `content` 存入 SpecRecord——`omega_spec_create(task_id, author, content=<语料行>)`
  即可，语料的可解析性由本仓 `trace` 三键与单行 JSON 约束保证（P1 验证测试已锁）。
- **路 B（主仓结构化）**：主仓新增 `SpecRecord.content` 的 JSON 解析路径，把
  `assertions[]` 提为结构化字段——改动面大，且与「content 自由文本」现状冲突，不推荐。

主仓落地时的最小动作（路 A）：在 omega 语料导入入口调
`omega_spec_create` 并把本仓语料行作为 `content` 传入——**无需改 SpecRecord 结构**。

### 3.3 步骤 2 方案：omega_verify 读入证据记录（待主仓落地）

`omega_verify` 当前判 spec 满足性；读入本仓证据记录的导入路径建议：

- 本仓 `to_omega_json` 产出的语料行经路 A 存入 SpecRecord 后，`omega_verify`
  解析 `content` 的 `assertions[].status`：`pass` 计满足、`fail` 计不满足、
  `waived` 带 `reason` 留痕（与 §2.3 ③ 一致）、`skip` 不计入判定。
- 覆盖率口径同源：`summary.passed / coverage.total` 即 omega_verify 的满足率。

**本仓侧已保证的兼容约束**（P1 验证测试锁定，report_test.mbt）：
- 语料是**单行合法 JSON**（可作 content 直接入 SpecRecord，无内嵌换行）；
- `trace` 三键齐全（contract / criterion_id / evidence_id）；
- `waived` assertion 必带 `reason`（禁止隐式跳过）。
