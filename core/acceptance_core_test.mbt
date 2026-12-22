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

///|
/// 边界（P0-3）：skip 优先于 waiver——同时登记 skip 与 waiver 时结论是 Skip。
test "judge_skip_takes_precedence_over_waiver" {
  let contract = one_criterion("c1", @core.Severity::Blocker)
  // skip 与 waiver 同时登记：judge 的分支顺序是 skip → waiver → result
  let r = @core.judge(contract, {}, { "c1": true }, Set::from_array(["c1"]))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Skip)
  assert_eq(r.summary.skipped, 1)
  assert_eq(r.summary.waived, 0)
}

///|
/// 边界（P0-3）：waiver 值为 false 时不豁免，走正常判定（fail：无结果）。
test "judge_waiver_false_falls_through_to_judge" {
  let contract = one_criterion("c1", @core.Severity::Major)
  let r = @core.judge(contract, {}, { "c1": false }, Set([], capacity=0))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Fail)
  assert_eq(r.summary.waived, 0)
  assert_true(r.verdicts[0].reason.contains("无证据"))
}

///|
/// 边界（P0-3）： waiver_reason 为空时用默认文案「已登记豁免」。
test "judge_waived_empty_reason_uses_default" {
  let contract = @core.Contract::{
    name: "test",
    criteria: [
      @core.Criterion::{
        id: "c1",
        desc: "无豁免理由项",
        severity: @core.Severity::Major,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "bob",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  let r = @core.judge(contract, {}, { "c1": true }, Set([], capacity=0))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Waived)
  assert_eq(r.verdicts[0].reason, "已登记豁免")
}

///|
/// 边界（P0-3）：多条混合状态——pass/fail/skip/waived 各计数正确。
test "judge_mixed_statuses_count_correctly" {
  let contract = @core.Contract::{
    name: "mixed",
    criteria: [
      @core.Criterion::{
        id: "p",
        desc: "过",
        severity: @core.Severity::Blocker,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
      @core.Criterion::{
        id: "f",
        desc: "败",
        severity: @core.Severity::Blocker,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
      @core.Criterion::{
        id: "s",
        desc: "跳",
        severity: @core.Severity::Minor,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
      @core.Criterion::{
        id: "w",
        desc: "豁",
        severity: @core.Severity::Minor,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "c",
        expires: "",
        waiver_reason: "x",
        skip: false,
      },
    ],
  }
  let results = {
    "p": result(true, "exit=0", ""),
    "f": result(false, "exit=1", "命令失败"),
  }
  let r = @core.judge(contract, results, { "w": true }, Set::from_array(["s"]))
  assert_eq(r.summary.passed, 1)
  assert_eq(r.summary.failed, 1)
  assert_eq(r.summary.skipped, 1)
  assert_eq(r.summary.waived, 1)
  assert_true(r.summary.has_blocker)
  assert_eq(r.coverage.total, 4)
  assert_eq(r.coverage.judged, 4)
}

///|
/// 边界（P0-3）：evidence_id 仅在 Pass 时非空（Fail/Skip/Waived 均空）。
test "judge_evidence_id_only_on_pass" {
  let contract = one_criterion("c1", @core.Severity::Blocker)
  let pass_r = @core.judge(
    contract,
    { "c1": result(true, "exit=0", "") },
    {},
    Set([], capacity=0),
  )
  assert_eq(pass_r.verdicts[0].evidence_id, "c1@exit=0")
  let fail_r = @core.judge(
    contract,
    { "c1": result(false, "exit=1", "败") },
    {},
    Set([], capacity=0),
  )
  assert_eq(fail_r.verdicts[0].evidence_id, "")
  let skip_r = @core.judge(contract, {}, {}, Set::from_array(["c1"]))
  assert_eq(skip_r.verdicts[0].evidence_id, "")
}

///|
/// 边界（P0-3）：无结果且无 skip/waiver ⇒ Fail，reason 含「无证据不判通过」。
test "judge_no_result_fails_with_reason" {
  let contract = one_criterion("c1", @core.Severity::Major)
  let r = @core.judge(contract, {}, {}, Set([], capacity=0))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Fail)
  assert_true(r.verdicts[0].reason.contains("无证据不判通过"))
}

///|
/// P2-3：waived_at 非时钟记录——Waived 结论携带 waived_at（取契约 expires），
/// 非 Waived 结论 waived_at 为空串（判定内核不读时钟，调用方注入）。
test "judge_waived_carries_waived_at_from_expires" {
  let contract = @core.Contract::{
    name: "test",
    criteria: [
      @core.Criterion::{
        id: "w1",
        desc: "豁免项带到期日",
        severity: @core.Severity::Major,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "alice",
        expires: "2027-03-01",
        waiver_reason: "待支持",
        skip: false,
      },
      @core.Criterion::{
        id: "p1",
        desc: "通过项",
        severity: @core.Severity::Blocker,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  let results = { "p1": result(true, "exit=0", "") }
  let r = @core.judge(contract, results, { "w1": true }, Set([], capacity=0))
  // Waived 结论携带 waived_at（契约 expires 派生）
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Waived)
  assert_eq(r.verdicts[0].waived_at, "2027-03-01")
  // 非 Waived 结论 waived_at 为空串
  assert_eq(r.verdicts[1].status, @core.VerdictStatus::Pass)
  assert_eq(r.verdicts[1].waived_at, "")
}

///|
/// P2-3：无 expires 的豁免（waiver_reason 有值但 expires 空）⇒ waived_at 为空串
/// （非时钟实现下无到期日可记，留空供外部调度器判「无到期日豁免」）。
test "judge_waived_without_expires_has_empty_waived_at" {
  let contract = @core.Contract::{
    name: "test",
    criteria: [
      @core.Criterion::{
        id: "w1",
        desc: "豁免项无到期日",
        severity: @core.Severity::Minor,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "bob",
        expires: "",
        waiver_reason: "环境限制",
        skip: false,
      },
    ],
  }
  let r = @core.judge(contract, {}, { "w1": true }, Set([], capacity=0))
  assert_eq(r.verdicts[0].status, @core.VerdictStatus::Waived)
  assert_eq(r.verdicts[0].waived_at, "")
}
