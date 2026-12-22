///|
/// 判定内核测试。判定内核是纯函数，因此可以穷举分支：
/// 每条规则都配一个正路径与一个负路径（**负向能红才算锁**）。

///|
/// 造一份只含一条验收项的契约。
fn one_criterion(id : String, severity : @core.Severity) -> @core.Contract {
  @core.Contract::{
    name: "test",
    criteria: [
      @core.Criterion::{
        id,
        desc: "测试用验收项",
        severity,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
}

///|
/// 造一条执行结果。
fn result(
  ok : Bool,
  observed : String,
  reason : String,
) -> @core.CriterionResult {
  @core.CriterionResult::{
    kind: @core.CriterionKind::Command,
    ok,
    observed,
    summary: "sum",
    reason,
  }
}

///|
/// 判据满足且有证据 ⇒ Pass。
test "judge_pass_with_evidence" {
  let contract = one_criterion("c1", @core.Severity::Blocker)
  let results = { "c1": result(true, "exit=0", "") }
  let r = @core.judge(contract, results, {}, Set([], capacity=0))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Pass)
  assert_eq(r.verdicts[0].evidence_id, "c1@exit=0")
  assert_eq(r.summary.passed, 1)
  assert_eq(r.summary.failed, 0)
}

///|
/// **负路径**：判据满足但缺证据 ⇒ Fail（不允许无证据通过）。
test "judge_fail_when_evidence_missing" {
  let contract = one_criterion("c1", @core.Severity::Blocker)
  let results = { "c1": result(true, "", "") }
  let r = @core.judge(contract, results, {}, Set([], capacity=0))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Fail)
  assert_eq(r.verdicts[0].reason, "判据满足但缺少证据记录")
  assert_eq(r.summary.failed, 1)
  assert_eq(r.summary.passed, 0)
}

///|
/// **负路径**：完全没有执行结果 ⇒ Fail。
test "judge_fail_when_no_result" {
  let contract = one_criterion("c1", @core.Severity::Blocker)
  let r = @core.judge(contract, {}, {}, Set([], capacity=0))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Fail)
  assert_eq(
    r.verdicts[0].reason,
    "未产生执行结果：无证据不判通过",
  )
}

///|
/// 判据不满足 ⇒ Fail，理由取执行结果的 reason。
test "judge_fail_carries_reason" {
  let contract = one_criterion("c1", @core.Severity::Major)
  let results = { "c1": result(false, "exit=1", "退出码 1 != 期望 0") }
  let r = @core.judge(contract, results, {}, Set([], capacity=0))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Fail)
  assert_eq(r.verdicts[0].reason, "退出码 1 != 期望 0")
}

///|
/// 显式跳过 ⇒ Skip，不计入失败。
test "judge_skip" {
  let contract = one_criterion("c1", @core.Severity::Blocker)
  let r = @core.judge(contract, {}, {}, Set::from_array(["c1"]))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Skip)
  assert_eq(r.summary.skipped, 1)
  assert_eq(r.summary.failed, 0)
}

///|
/// 豁免 ⇒ Waived，理由取契约里的 waiver_reason。
test "judge_waived" {
  let contract = @core.Contract::{
    name: "test",
    criteria: [
      @core.Criterion::{
        id: "c1",
        desc: "待销账项",
        severity: @core.Severity::Major,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "someone",
        expires: "2027-02-01",
        waiver_reason: "native 后端待支持",
        skip: false,
      },
    ],
  }
  let r = @core.judge(contract, {}, { "c1": true }, Set([], capacity=0))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Waived)
  assert_eq(r.verdicts[0].reason, "native 后端待支持")
  assert_eq(r.summary.waived, 1)
}

///|
/// 阻断级失败 ⇒ has_blocker = true。
test "judge_blocker_sets_flag" {
  let contract = one_criterion("c1", @core.Severity::Blocker)
  let results = { "c1": result(false, "exit=2", "命令失败") }
  let r = @core.judge(contract, results, {}, Set([], capacity=0))
  assert_true(r.summary.has_blocker)
}

///|
/// 非阻断级失败 ⇒ has_blocker = false。
test "judge_non_blocker_does_not_set_flag" {
  let contract = one_criterion("c1", @core.Severity::Minor)
  let results = { "c1": result(false, "exit=2", "命令失败") }
  let r = @core.judge(contract, results, {}, Set([], capacity=0))
  assert_false(r.summary.has_blocker)
}

///|
/// 判定结果可复现：同输入两次跑，结论与证据 id 逐项相同。
test "judge_is_deterministic" {
  let contract = one_criterion("c1", @core.Severity::Blocker)
  let results = { "c1": result(true, "exit=0", "") }
  let a = @core.judge(contract, results, {}, Set([], capacity=0))
  let b = @core.judge(contract, results, {}, Set([], capacity=0))
  assert_eq(a.verdicts[0].status, b.verdicts[0].status)
  assert_eq(a.verdicts[0].evidence_id, b.verdicts[0].evidence_id)
  assert_eq(a.summary.passed, b.summary.passed)
}

///|
/// 覆盖率：已判定条数 = 总条数。
test "judge_coverage" {
  let contract = one_criterion("c1", @core.Severity::Blocker)
  let results = { "c1": result(true, "exit=0", "") }
  let r = @core.judge(contract, results, {}, Set([], capacity=0))
  assert_eq(r.coverage.total, 1)
  assert_eq(r.coverage.judged, 1)
  assert_eq(r.coverage.waived, 0)
}

///|
/// 豁免计入覆盖率明细：waived 与 pass/fail 分开计数。
test "judge_coverage_counts_waived" {
  let contract = @core.Contract::{
    name: "test",
    criteria: [
      @core.Criterion::{
        id: "c1",
        desc: "豁免项",
        severity: @core.Severity::Major,
        spec: @core.empty_spec(@core.CriterionKind::File),
        owner: "alice",
        expires: "2027-02-01",
        waiver_reason: "待支持",
        skip: false,
      },
    ],
  }
  let r = @core.judge(contract, {}, { "c1": true }, Set([], capacity=0))
  assert_eq(r.coverage.total, 1)
  assert_eq(r.coverage.judged, 1)
  assert_eq(r.coverage.waived, 1)
  assert_eq(r.summary.passed, 0)
  assert_eq(r.summary.waived, 1)
}

///|
/// **边界**：空契约（零验收项）判出零覆盖率，不 panic。
test "judge_empty_contract" {
  let contract = @core.Contract::{ name: "empty", criteria: [], }
  let r = @core.judge(contract, {}, {}, Set([], capacity=0))
  assert_eq(r.verdicts.length(), 0)
  assert_eq(r.coverage.total, 0)
  assert_eq(r.coverage.judged, 0)
  assert_eq(r.coverage.waived, 0)
}
