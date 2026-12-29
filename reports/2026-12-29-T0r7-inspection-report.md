# T0r7 触发式巡检报告（2026-12-29）

## 结果摘要

- 任务 T0r7（moon-acceptance，claim agent=deveco）四项巡检目标全部完成：
  1. **全量回归保基线**：`moon test --target js` 201/201 全绿（超过 200/200 基线）；
     `moon test --target native` 201/201 全绿；`moon test --target all` 退出 0。
  2. **工具链 rc3 适配验证**：moon 0.1.20261218 / moonc v1.0.0-rc3+59b6157b9；
     `moon check --deny-warn` js/native 均 0 warning；`moon fmt --check` exit 0；
     `moon build --target js --release` 与 `native --release` 均成功。
  3. **参赛材料完备核对与补缺**：README 读数与工具链版本对齐、新增示例节；
     toolchain.json 对齐 rc3；CI 补 build 步骤并显式双后端测试。
     LICENSE / 5 份示例 / core 零 import / CLI 三子命令 / moon publish 已核。
  4. **寻虫-修复-验证**：复核 BUG-45（first_number 文首孤立符号假红）修复在位，
     回归锁与双后端全量测试绿；5 份示例 CLI 端到端读数符合预期。
- 未 claim/submit 失败（claim 成功）。

## 改动清单

- `README.md`：测试读数 165/165 → 2026-12-29 实跑 201/201；工具链行改为
  `moon 0.1.20261218`（moonc rc3）；新增「示例」节（5 份契约命令 + 当次读数）。
- `toolchain.json`：`moon` 0.1.20261207 → 0.1.20261218，补 `moonc` 字段，
  `moon_min` 保留 0.1.20261207。
- `.github/workflows/stable_check.yml`：新增 `moon build`（js/native release）；
  测试步骤改为显式 `--target js` / `--target native`。
- `memory/2026-12-29.md`：追加 T0r7 巡检日志。
- 另含 T0r6 遗留未提交改动（`exec/executor.mbt`、`exec/runtime_wbtest.mbt`、
  `memory/bugs.md` BUG-45 修复）已随本轮复核。

## 资源消耗

- 未触发外部网络/模型调用；仅本地 moon 工具链与 node CLI 探针。

## 遗留风险

- `issue_scan` MCP 工具此前调用超时，本轮未复测，静态规则扫描面未取得结果。
- 未执行 git commit（按纪律仅在显式请求时提交）。

## 后续建议

- 确认后提交上述改动（README / toolchain.json / CI / 日志 / BUG-45 修复）。
- 排查 `issue_scan` 超时（疑与 `.mooncakes` / `_build` 大目录有关）。

## 来源

- T0r7 任务描述（fist-mbt，namespace=moon-acceptance）。
- 实跑命令输出（见 memory/2026-12-29.md）。
