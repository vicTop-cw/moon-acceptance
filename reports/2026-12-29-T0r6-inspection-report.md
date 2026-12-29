# T0r6 触发式巡检报告（2026-12-29）

## 结果摘要

- 任务 T0r6（moon-acceptance，claim agent=deveco）三类巡检目标全部完成：
  1. **全量回归保基线**：`moon test --target js` 开工基线 200/200 保持；
     改动后 js 201/201、native 201/201 双绿。
  2. **工具链 rc3 适配验证**：本机 moon 0.1.20261218 + moonc v1.0.0-rc3，
     `moon check --deny-warn`（js/native）0 warning、`moon fmt --check` exit 0、
     `moon build --target js --release` 成功、CLI 在 examples 上端到端通过。
  3. **寻虫-修复-验证**：发现并修复 BUG-45（`exec/executor.mbt::first_number`
     遇文首孤立 `-`/`+`/`.` 时中止扫描导致 metric 假红 no-number），
     新增回归锁 `exec/runtime_wbtest.mbt::first_number_skips_lone_symbols_before_number`，
     CLI 端到端同一契约 fail→pass（evidence_id=m@score=42）。

## 改动清单

- `exec/executor.mbt`：`first_number` 改为按候选片段逐段扫描，失败的孤立符号段跳过继续。
- `exec/runtime_wbtest.mbt`：新增 1 条白盒回归锁测试。
- `memory/bugs.md`：追加 BUG-45 条目（FIXED）。

## 资源消耗

- 未触发外部网络/模型调用；仅本地 moon 工具链与 node 运行 CLI 探针。

## 遗留风险

- `issue_scan` MCP 工具两次调用均返回 `-32001 Request timed out`，静态规则扫描面本轮未取得结果。
- `toolchain.json` 仍记录 moon `0.1.20261207`，未随本机 rc3（0.1.20261218）刷新——是否更新需用户决定。

## 后续建议

- 确认后把 `toolchain.json` 的 moon 版本字段对齐当前工具链。
- 排查 `issue_scan` MCP 超时（疑似在含 `.mooncakes`/`_build` 的大目录上超时）。

## 来源

- T0r6 任务描述（fist-mbt，namespace=moon-acceptance）。
- 实跑命令输出（见 memory/2026-12-29.md）。
