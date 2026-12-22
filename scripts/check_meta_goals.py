"""校验本仓 plans/meta/*.yaml 的元计划 schema 合规性。

历史背景（2026-12-21）：本脚本原设计为**借用** fist-mbt 的 `_bughunt_patrol.py`
load_meta() 实现（不建第二份解析器，避免双份漂移）。但 fist-mbt 侧该源文件
已缺失（只剩 `__pycache__/_bughunt_patrol.cpython-313.pyc`，源 .py 不在），
借用路径断裂——本脚本改为**内实现**符合 schema 的 load_meta 校验器。

schema 口径来源（fist-mbt `plans/meta/_schema.example.yaml` 硬规则）：
  - goal_id / title / status 必填（缺一 RuntimeError）
  - 顶层必须是映射（非 list / 非 scalar）
  - goal_id 全目录唯一
  - acceptance 每条必须可判定（非空，含可观测证据措辞）
  - status ∈ {active, saturated, retired}
  - derived_from 必填（上游依据：计划 slug / 任务 id / 决策）

⚠️ 双份解析漂移声明：本实现是 schema 的**复刻**而非真源。fist-mbt 恢复
   `_bughunt_patrol.py` 后应切换回借用模式（删本文件的 load_meta，改回
   importlib 借用）——届时本文件的 schema 校验逻辑作废，仅留口径对账注释。

用法：
    python scripts/check_meta_goals.py
退出码：
    0 —— 全部目标通过校验
    2 —— 校验失败（非法 YAML / 缺字段 / goal_id 冲突 / acceptance 空）
"""

from __future__ import annotations

import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
META_DIR = ROOT / "plans" / "meta"

# schema 硬校验字段（fist-mbt _schema.example.yaml 口径）
REQUIRED_FIELDS = ("goal_id", "title", "status")
VALID_STATUS = ("active", "saturated", "retired")


def load_meta(meta_dir: Path) -> list[dict]:
    """加载并硬校验 meta 目录下所有 *.yaml（复刻 fist-mbt load_meta 口径）。

    硬规则（缺一即 RuntimeError，对齐 fist-mbt _schema.example.yaml）：
      - 顶层必须是映射
      - goal_id / title / status 必填
      - status ∈ {active, saturated, retired}
      - goal_id 全目录唯一
      - derived_from 必填（上游依据）
      - acceptance 非空且每条为可判定字符串
    """
    goals: list[dict] = []
    seen_ids: set[str] = set()
    yaml_files = sorted(meta_dir.glob("*.yaml"))
    # _schema.example.yaml 是模板不是真目标——跳过（对齐 fist-mbt 口径：
    # 模板文件名以 _ 开头，load_meta 扫不到它）
    yaml_files = [f for f in yaml_files if not f.name.startswith("_")]
    if not yaml_files:
        raise RuntimeError(f"no *.yaml goal files under {meta_dir}")
    for f in yaml_files:
        doc = yaml.safe_load(f.read_text(encoding="utf-8"))
        # 顶层必须是映射
        if not isinstance(doc, dict):
            raise RuntimeError(
                f"{f.name}: top-level must be a mapping, got {type(doc).__name__}"
            )
        # 必填字段硬校验
        for field in REQUIRED_FIELDS:
            if field not in doc or doc[field] in (None, ""):
                raise RuntimeError(f"{f.name}: missing required field '{field}'")
        goal_id = str(doc["goal_id"]).strip()
        if not goal_id:
            raise RuntimeError(f"{f.name}: goal_id is empty")
        # goal_id 全目录唯一
        if goal_id in seen_ids:
            raise RuntimeError(f"{f.name}: duplicate goal_id '{goal_id}'")
        seen_ids.add(goal_id)
        # status 枚举
        status = str(doc["status"]).strip()
        if status not in VALID_STATUS:
            raise RuntimeError(
                f"{f.name}: invalid status '{status}' (expected one of {VALID_STATUS})"
            )
        # derived_from 必填（上游依据）
        if "derived_from" not in doc:
            raise RuntimeError(f"{f.name}: missing required field 'derived_from'")
        # acceptance 非空且每条为可判定字符串
        acc = doc.get("acceptance") or []
        if isinstance(acc, str):
            acc = [acc]
        if not acc:
            raise RuntimeError(
                f"{f.name} ({goal_id}): acceptance is empty "
                "(schema requires each criterion be judgeable)"
            )
        for i, crit in enumerate(acc):
            if not isinstance(crit, str) or not crit.strip():
                raise RuntimeError(
                    f"{f.name} ({goal_id}): acceptance[{i}] is not a non-empty string"
                )
        goals.append({"doc": doc, "file": f.name, "goal_id": goal_id})
    return goals


def main() -> int:
    try:
        goals = load_meta(META_DIR)
    except Exception as exc:  # noqa: BLE001
        print(f"FAIL: 元计划校验不通过：{exc}")
        return 2

    if not goals:
        print("FAIL: plans/meta/ 下没有可校验的目标")
        return 2

    active = 0
    for g in goals:
        doc = g["doc"]
        status = doc.get("status")
        acc = doc.get("acceptance") or []
        if isinstance(acc, str):
            acc = [acc]
        if status == "active":
            active += 1
        print(
            f"OK: {g['goal_id']} | status={status} | "
            f"acceptance={len(acc)} 条 | priority={doc.get('priority')} | "
            f"file={g['file']}"
        )
    print(f"通过：共 {len(goals)} 个目标，其中 active {active} 个")
    return 0


if __name__ == "__main__":
    sys.exit(main())
