# moon-acceptance 发展方向计划（2026-12-22 制定）

> **勾选回写 2026-12-24·监工**：P0-P3 与 P5 全部落地——逐项已完成但 P0/P1 从未回写勾选（「自述滞后于现状」漂移）。当前证据：core 20 测试（≥20）、BUG-40..44 验证在位、Omega to_omega_json 11 测试 + 映射定稿、D3 preflight 拦截（fist-mbt 424e97606）、js/native 194/194 全绿。全部勾为完成；真实增量见各提交与 CHANGELOG。


> 状态：**活跃计划**——按优先级逐条推进，每完成一条回写本文件的「已完成」标记。
> 依据：元计划 `plans/meta/moon-acceptance-delivery-gate.yaml` 的 10 条 acceptance +
> 已知边界（README §已知边界 / docs/contract-dsl-spec.md §9）+ bugs 账本 44 条清点。

## 0. 现状基线（2026-12-22 摸底读数）

| 维度 | 读数 |
| --- | --- |
| 代码规模 | 7425 行（core 344 / contract 1001 / evidence 436 / exec 722+runtime 404 / report 419 / cli 880） |
| 测试 | 165 例（js 165/165 + native 165/165 全绿）；测试分布 contract 49 / cli 33 / exec 31 / evidence 17 / report 13 / core 12 |
| 七类判据 | 全部有执行器实现（command/file/http/metric/file-content/command-exists/json-path） |
| 报告三形态 | to_json / to_markdown / to_junit_xml + to_omega_json（Omega 语料）全实现 |
| CLI | check / explain / coverage 三子命令 + --emit-omega + --format 三态 |
| 示例 | 5 个契约（extended-checks / failing-gate / library-self-check / skip-partial / waiver-allow） |
| CI | stable_check.yml（check + build + test 三流程，三 OS matrix） |
| 版本锚点 | git ea33183（2026-12-21 首次提交，65 文件） |
| bugs 账本 | 44 条（BUG-1..44），最近 5 条为 12-20 巡检批 |

## 1. 发展方向（按优先级排序）

### P0 · 缺陷账本清零与质量加固（本周）

bugs 账本 44 条中已修 FIXED 的占绝大多数；**重点**：
- [x] **P0-1**：清点 44 条中 NOT-FIXED / 未验证项，逐条复核现状（账本口径可能滞后于代码）
- [x] **P0-2**：BUG-40..44（12-20 巡检批：--help 出路 / README 退出码口径 / Omega JSONL 黏行 / Markdown 反斜杠 / command-exists 引号）逐条验证修复仍在位
- [x] **P0-3**：测试盲区扫描——core 包仅 12 例（判定内核是立身之本），补确定性/缺证据/边界用例至 ≥20

### P1 · Omega 集成落地（fist-mbt 接入口，下周）

`docs/competition/omega-integration-mapping.md` 已是语义对齐草案（只定义对应关系，未写主仓代码）：
- [x] **P1-1**：omega_json 语料格式与 fist-mbt `omega_spec_create` 的字段对表实跑验证（本仓 to_omega_json 产出 → fist-mbt 侧导入路径）
- [x] **P1-2**：契约→omega 语料的 CLI 通道（`check --emit-omega` 已实现，补「fist-mbt 侧消费该语料」的端到端用例）
- [x] **P1-3**：验收项粒度对齐（一个 Omega 任务的多条 assertion ↔ 本仓契约多条 check item）

### P2 · 判定内核硬化（第二阶段 roadmap 的前置）

已知边界中「candidate_saturated 饱和判定」列入第二阶段——**但本期可做前置准备**：
- [x] **P2-1**：coverage 口径扩展（judged/total/waived 已有；补「判据类型覆盖矩阵」——七类判据各覆盖多少）——**已完成（2026-12-22）**：Coverage 加 `kind_counts: Array[Int32]`（7 项，顺序同 CriterionKind），judge 按契约声明计数；13 个构造点批量补齐；js 177/177 全绿。
- [x] **P2-2**：证据溯源链完整性校验（chain_problems 已有；补「孤儿证据」检测——evidence 有记录但无判据引用）——**已完成（2026-12-22）**：verify_chain 补孤儿检测（证据存在但无判定引用 ⇒ 点名「孤儿证据」供人工复核）；2 个测试（孤儿检出 + 无孤儿正向对照）。
- [x] **P2-3**：skip/waiver 的审计面（skip 已实现 run_all_skipping；waiver 已有；补「豁免到期提醒」的**非时钟实现**——记录 waived_at 供外部调度器读取，不违反「判定内核不读时钟」边界）——**已完成（2026-12-22）**：Verdict 加 `waived_at`（Waived 取契约 expires 派生，非 Waived 空串；判定内核不读时钟，调用方注入）；17 个构造点批量补齐；2 个测试（expires 派生 + 无 expires 空串）。

### P3 · 发布与分发（moon publish 就绪）

元计划 acceptance 第 10 条要求 `moon publish` 后可查：
- [x] **P3-1**：版本号策略（当前 0.1.0；发布前 bump + CHANGELOG 节 + tag）——**已完成（2026-12-22）**：发布版本 0.1.16（延续 CHANGELOG v0.1.15 序列；moon.mod 0.1.0→0.1.16 对齐历史遗留）+ CHANGELOG 补 v0.1.16 节 + git tag v0.1.16。
- [x] **P3-2**：`moon publish` 实跑（dry-run → 正式 → `moon view` 可查核验）——**已完成（2026-12-22）**：dry-run 202 → 正式 200 OK → `moon view vicTop-cw/moon-acceptance` 回 0.1.16（Published 2026-12-22，元计划 acceptance 第 10 条达成）。
- [x] **P3-3**：README 安装/使用段补 mooncakes 消费方式（`moon add vicTop-cw/moon-acceptance`）——**已存在（无需补）**：README 快速上手节首条即 `moon add vicTop-cw/moon-acceptance`。

### P4 · 明确不做（范围纪律，防漂移）

以下**不进任何阶段的承诺**（AGENTS.md「范围纪律」+ spec §9）：
- ❌ 契约里写任何脚本（不做第二门语言）
- ❌ 证据签名 / Merkle 根 / 审计哈希链（该层已有项目覆盖）
- ❌ CI 编排器（只判什么，不跑什么）
- ❌ 测试框架 / 代码覆盖率统计 / 属性测试生成器
- ❌ LLM 评测 / 数据库连接 / 分布式调度 / 任务编排
- ❌ 多契约继承/分组（第二阶段候选，未拍板前不写）
- ❌ 自动判红到期豁免（依赖日期注入，本期范围收窄）

### P5 · 已落地增强（2026-12-22，P2 字段渲染 + DSL 易用性）

P0-P3 完成后的增量增强（不越 P4 边界，纯渲染层与解析层）：
- [x] **P5-1**：report 渲染 P2 字段——`to_json` coverage 补 `kind_counts`（7 类判据覆盖矩阵，只渲染非零项，`kind_name_at` 函数化避开 MoonBit Array const 限制）+ verdicts 补 `waived_at`（Waived 项携带豁免登记时间）；2 个渲染测试。提交 3d67c2e。
- [x] **P5-2**：CLI 渲染 P2 字段——`format_explain` 对 Waived 项携带「豁免至=」（Pass/Skip/Fail 不渲染）+ `format_coverage` 对非零 kind_counts 追加「判据种类 command×2 file×1」摘要（全零不追加避免噪音）；3 个渲染测试。提交 b9ff7db。
- [x] **P5-3**：contract DSL 别名归一化——`parse_kind` 加 cmd/exists/http-status/metric-value/content/jsonpath；`parse_severity` 加 critical/block→blocker、warn/warning/must→major、nit/trivial/info→minor；`parse_compare` 加 ge/>=→gte、le/<=→lte、equal/==→eq；主名回归 + 未知名仍报错（不静默降级）；3 个别名测试。提交 b9c0daa。
- [x] **P5-4**：证据时效管理（P2 waived_at 的自然后续）——`EvidenceStore::stale_ids(store, now)` 列出比 now 更旧的证据 id。非时钟实现（与 waived_at 同纪律）：now 由调用方注入（ISO-8601）保证可复现；比较是纯字符串字典序。口径：observed_at 空 ⇒ stale（无时效证据不可信）；< now ⇒ stale；>= now ⇒ fresh。只读不改集合。3 个测试（空 observed_at/旧于 now/等于 now 边界）。提交 8c34542。
- [x] **P5-5**：CLI 证据时效摘要——`collect_max_expires` helper（契约最晚豁免到期日，无豁免返回空串跳过）+ check 主流程覆盖率摘要后点名过期证据（stale_ids(max_exp) 非空 ⇒ 「证据时效：≤max_exp 有 N 条可能过期」供人工复核）。非时钟纪律——CLI 不读系统时钟，参考时刻取契约自身 expires。js/native 197/197 全绿。提交 e15a0e8。
- **exec 边界测试补强**（P0 延伸）：CommandExists/Http/Metric 各 3 例边界（空 program/空 url/状态码不符/空 body/空 path/no-number/阈值边界）；js 186/186。提交 cfd2272/b4facb2/5c44673。

## 2. 推进节奏

| 批次 | 内容 | 验收 |
| --- | --- | --- |
| 第 1 批（本周） | P0 全部 | 44 条账本清点完毕 + core 测试 ≥20 + 双后端全绿 |
| 第 2 批（下周） | P1 全部 | Omega 语料端到端用例 + fist-mbt 侧导入验证 |
| 第 3 批 | P2 前置准备 | coverage 矩阵 + 孤儿证据检测 + waived_at 记录 |
| 第 4 批 | P3 发布 | moon publish 0.1.0 → moon view 可查 |

**每批完成回写本文件**（勾选 + 读数），不一次铺开——范围纪律是本仓立身之本。

## 3. 与 fist-mbt 主仓的协同

- 本仓元计划 `plans/meta/` 由人/管家决定是否登记到主仓（本仓不代写主仓目录）
- Omega 集成（P1）落地时按映射草案在 **fist-mbt 侧**新增 omega 语料导入路径（主仓代码，非本仓）
- 本仓改动不影响主仓已跟踪文件（AGENTS.md「不碰 fist-mbt 主仓的已跟踪文件」纪律延续）
