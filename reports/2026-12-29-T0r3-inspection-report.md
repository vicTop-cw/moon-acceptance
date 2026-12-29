# T0r3 触发式巡检报告（2026-12-29）

## 结果摘要

- claim：T0r3（namespace=moon-acceptance，assignee=deveco，agent=deveco）。
- ① 全量回归保基线：`moon test --target js` 201/201（≥ 200 基线，未跌破）；`moon test --target native` 201/201。
- ② 工具链 rc3 适配验证：moon 0.1.20261218 / moonc v1.0.0-rc3+59b6157b9；
  `moon check --deny-warn`（js/native）exit 0；`moon fmt --check` exit 0；
  `moon build --target js --release` 与 `moon build --target native --release` 均 exit 0。
- ③ 参赛材料完备（年度赛验收条目逐项实跑核对）：
  - 元计划校验：`python scripts/check_meta_goals.py` 通过（`moon-acceptance-delivery-gate` acceptance 10 条，exit 0）；
  - core 零 import：`core/moon.pkg` 仅 `supported_targets`，`core/*.mbt` import 行数 0；`judge_fail_when_evidence_missing` / `judge_is_deterministic` 用例在位；
  - README：是什么/快速上手/示例/环境要求/架构/当前状态/已知边界/许可证齐备，示例读数为当次实跑；
  - examples（5 份）当次实跑：library-self-check 5 pass exit 0；extended-checks 3 pass exit 0；failing-gate 1 blocker fail exit 1（预期）；skip-partial exit 0；waiver-allow 豁免 1 exit 0；`--emit-omega temp/emit_check.jsonl` 落盘 1 行成功；
  - CLI 三子命令：check / explain / coverage 均 exit 0；错误路径出口码 3 / 2 / 3 与 §8 一致；
  - LICENSE：Apache-2.0；CI `stable_check.yml` 覆盖 check（3 OS 矩阵）/ fmt diff / build（js+native release）/ test（js+native 含 --release）/ meta 校验；
  - `moon view vicTop-cw/moon-acceptance` 可查，Latest 0.1.17。
  - 本轮材料无需新增补缺（T0r6/T0r7 的在途 README / toolchain.json / CI 改动已在工作区并核对通过）。
- ④ 寻虫-修复-验证：`issue_scan` 再次 `-32001 Request timed out`（上次已记的遗留风险未解）；
  人工复核 CLI 参数/出口码/证据链/契约校验/示例边界，未发现新增可复现缺陷；
  保留 BUG-45 回归锁 `exec/runtime_wbtest.mbt::first_number_skips_lone_symbols_before_number`；
  另记一条观察（非缺陷，不改行为）：CLI 证据 `observed_at` 恒留空 + `stale_ids` 口径「空 ⇒ stale」，
  故契约含豁免日期时 check 摘要会始终点名全部证据「可能过期」——属 P5-4/P5-5 已文档化口径，改动需先改 spec。

## 改动清单

- 本轮无源码改动；仅追加 `memory/2026-12-29.md` 与本报。
- 工作区已有前序轮次 T0r6/T0r7 未提交改动（`exec/executor.mbt`、`exec/runtime_wbtest.mbt`、`memory/bugs.md`、
  `README.md`、`toolchain.json`、`.github/workflows/stable_check.yml`），本轮复核通过但未提交（按纪律待显式请求）。

## 资源消耗

- 纯本地 moon 工具链 + node CLI 探针，无外部网络/模型调用（`moon view` 一次只读查询）。

## 遗留风险

- 工作区改动未提交。
- `issue_scan` MCP 工具持续超时，静态规则扫描面未取得结果。

## 后续建议

- 显式确认后提交工作区改动（含 BUG-45 修复与材料补齐）。
- 为 `stale_ids` CLI 摘要口径与 `observed_at` 留空的一致性做一次 spec 决策（是否需要为证据注入观察时刻）。

## 来源

- T0r3 任务描述（fist-mbt，namespace=moon-acceptance）。
- `plans/meta/moon-acceptance-delivery-gate.yaml` acceptance 10 条。
- 本轮实跑命令输出（moon check/test/build/fmt、CLI 示例实跑、check_meta_goals.py）。
