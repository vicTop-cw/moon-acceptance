///|
/// moon-acceptance / contract
///
/// 契约 DSL 的解析层。输入 YAML/JSON 文本，输出 `core.Contract`。
///
/// 边界：**只支持声明式**，不支持任意脚本——避免契约变成第二门语言。
/// 解析失败一律带行号报错，不静默跳过（fail-closed）。

///|
/// 解析错误。
#derive(Eq, Debug)
pub(all) struct ContractError {
  /// 错误消息。
  message : String
  /// 行号；无行号信息时为 0。
  line : Int32
}

///|
/// 契约解析结果。
#derive(Eq, Debug)
pub(all) enum ParseOutcome {
  /// 解析成功。
  Ok(@core.Contract)
  /// 解析失败。
  Err(ContractError)
}

///|
/// 判据种类名 → 枚举。未知名即报错（不做静默降级）。
/// 常用别名归一（DSL 易用性）：cmd→command、exists→command-exists、
/// http-status→http、metric-value→metric、content→file-content、jsonpath→json-path。
pub fn parse_kind(name : String) -> Result[@core.CriterionKind, String] {
  match name {
    "command" | "cmd" => Ok(@core.CriterionKind::Command)
    "file" => Ok(@core.CriterionKind::File)
    "http" | "http-status" => Ok(@core.CriterionKind::Http)
    "metric" | "metric-value" => Ok(@core.CriterionKind::Metric)
    "file-content" | "content" => Ok(@core.CriterionKind::FileContent)
    "command-exists" | "exists" => Ok(@core.CriterionKind::CommandExists)
    "json-path" | "jsonpath" => Ok(@core.CriterionKind::JsonPath)
    _ => Err("未知判据种类：" + name)
  }
}

///|
/// 严重级别名 → 枚举。未知名即报错。
/// 常用别名归一：critical/block→blocker、warn/warning/must→major、
/// nit/trivial/info→minor。
pub fn parse_severity(name : String) -> Result[@core.Severity, String] {
  match name {
    "blocker" | "critical" | "block" => Ok(@core.Severity::Blocker)
    "major" | "warn" | "warning" | "must" => Ok(@core.Severity::Major)
    "minor" | "nit" | "trivial" | "info" => Ok(@core.Severity::Minor)
    _ => Err("未知严重级别：" + name)
  }
}

///|
/// 比较方向名 → 枚举。未知名即报错。
/// 常用别名归一：ge/>=→gte、le/<=→lte、equal/==→eq。
pub fn parse_compare(name : String) -> Result[@core.CompareOp, String] {
  match name {
    "gte" | "ge" | ">=" => Ok(@core.CompareOp::Gte)
    "lte" | "le" | "<=" => Ok(@core.CompareOp::Lte)
    "eq" | "equal" | "==" => Ok(@core.CompareOp::Eq)
    _ => Err("未知比较方向：" + name)
  }
}

///|
/// 构造一条带行号的解析错误。
fn perr(message : String, line : Int32) -> ParseOutcome {
  let prefix = if line > 0 { "第 " + line.to_string() + " 行：" } else { "" }
  ParseOutcome::Err(ContractError::{ message: prefix + message, line, })
}

///|
/// 在原文里找第一处包含 `needle` 的行，返回 1-based 行号；找不到返回 0。
///
/// YAML 解析成数据结构后丢掉了每个字段的行号，结构错误需要回查原文补行号
/// ——规格 §5 要求错误必须带行号，缺行号的错误等于让维护者自己找。
fn line_of(text : String, needle : String) -> Int32 {
  let mut idx = 0
  for line in text.split("\n") {
    idx = idx + 1
    if line.contains(needle) {
      return idx
    }
  }
  0
}

///|
/// 找「键在、值却为空」的那一行（形如 `id:` / `- id:`，冒号后无取值），
/// 返回 1-based 行号；找不到返回 0。
///
/// `line_of(text, "id: ")` 这种「键 + 空格 + 值」的找法在**值本来就是空**时必然
/// 落空（行里只有 `id:`），错误于是丢掉行号——而规格 §5 要求每条结构错误都带
/// 行号，缺行号的错误等于让维护者自己找。
fn line_of_empty_key(text : String, key : String) -> Int32 {
  let mut idx = 0
  for line in text.split("\n") {
    idx = idx + 1
    let t = line.trim().to_owned()
    if t == key + ":" || t == "- " + key + ":" {
      return idx
    }
  }
  0
}

///|
/// 取标量的字符串形态。映射/序列不是合法标量，返回 None。
fn scalar_text(v : @yaml.Yaml) -> String? {
  match v {
    @yaml.Yaml::String(s) => Some(s)
    @yaml.Yaml::Integer(i) => Some(i.to_string())
    @yaml.Yaml::Real(d, ..) => Some(d.to_string())
    @yaml.Yaml::Boolean(b) => Some(b.to_string())
    @yaml.Yaml::Null => Some("")
    _ => None
  }
}

///|
/// 取字符串数组（`command` 的 argv 形态）。
fn string_array(v : @yaml.Yaml) -> Array[String]? {
  match v {
    @yaml.Yaml::Array(items) => {
      let out = []
      for item in items {
        match scalar_text(item) {
          Some(s) => out.push(s)
          None => return None
        }
      }
      Some(out)
    }
    _ => None
  }
}

///|
/// 取整数字面量。
fn integer_of(v : @yaml.Yaml) -> Int32? {
  match v {
    @yaml.Yaml::Integer(i) => Some(i.to_int())
    _ => None
  }
}

///|
/// 取浮点字面量（整数可提升）。
fn double_of(v : @yaml.Yaml) -> Double? {
  match v {
    @yaml.Yaml::Real(d, ..) => Some(d)
    @yaml.Yaml::Integer(i) => Some(i.to_double())
    _ => None
  }
}

///|
/// 去掉文本开头的 UTF-8 BOM（U+FEFF）。
///
/// Windows 编辑器（记事本、PowerShell 5.1 的 `-Encoding utf8`）默认写 BOM。
/// YAML 解析器会把 BOM 当成第一个键的一部分，于是 `name` 变成 `\uFEFFname`，
/// 契约报「顶层未知字段：﻿name」——错误信息指向一个看起来完全正确的字段，
/// 维护者根本猜不到是编码问题。输入兼容属于解析层职责，在入口处剥掉它。
fn strip_leading_bom(text : String) -> String {
  let mut out = ""
  let mut first = true
  for ch in text {
    if first && ch.to_int() == 0xFEFF {
      first = false
      continue
    }
    first = false
    out = out + ch.to_string()
  }
  out
}

///|
/// 解析一份契约文本（YAML；JSON 是 YAML 1.2 的子集，走同一条路径）。
///
/// 解析失败一律带行号（fail-closed），不静默跳过、不静默降级。
pub fn parse_contract(raw_text : String) -> ParseOutcome {
  let text = strip_leading_bom(raw_text)
  let docs = @yaml.Yaml::load_from_string(text) catch {
    @yaml.YamlError(info~, mark~) => return perr(info, mark.line.to_int() + 1)
  }
  if docs.length() == 0 {
    return perr("空文档：契约至少需要 name 与 criteria", 1)
  }
  if docs.length() > 1 {
    return perr("不支持多文档 YAML，请拆分契约文件", 1)
  }
  let root = match docs[0] {
    @yaml.Yaml::Map(m) => m
    _ => return perr("顶层必须是映射（name / criteria）", 1)
  }
  let top_unknown = unknown_keys(root, top_keys())
  if top_unknown.length() > 0 {
    return perr(
      "顶层未知字段：" +
      unknown_text(top_unknown) +
      "（可用字段：name / criteria）",
      line_of(text, top_unknown[0] + ":"),
    )
  }
  let name = match root.get("name") {
    Some(v) =>
      match scalar_text(v) {
        Some(s) => s
        None => return perr("name 必须是字符串", line_of(text, "name:"))
      }
    None => return perr("缺少必填字段 name", line_of(text, "criteria:"))
  }
  if name == "" {
    return perr("契约名 name 不得为空", line_of(text, "name:"))
  }
  let items = match root.get("criteria") {
    Some(@yaml.Yaml::Array(a)) => a
    Some(_) =>
      return perr("criteria 必须是列表", line_of(text, "criteria:"))
    None => return perr("缺少必填字段 criteria", 0)
  }
  if items.length() == 0 {
    return perr("criteria 不得为空", line_of(text, "criteria:"))
  }
  let criteria = []
  let seen = []
  for item in items {
    let m = match item {
      @yaml.Yaml::Map(m) => m
      _ =>
        return perr(
          "criteria 的每一项都必须是映射",
          line_of(text, "criteria:"),
        )
    }
    let item_unknown = unknown_keys(m, criterion_keys())
    if item_unknown.length() > 0 {
      return perr(
        "验收项未知字段：" +
        unknown_text(item_unknown) +
        "（可用字段：id / desc / severity / kind / spec / owner / expires / waiver_reason / skip）",
        line_of(text, item_unknown[0] + ":"),
      )
    }
    let id = match m.get("id") {
      Some(v) =>
        match scalar_text(v) {
          Some(s) => s
          None => return perr("id 必须是字符串", line_of(text, "id:"))
        }
      None =>
        return perr(
          "验收项缺少必填字段 id",
          line_of(text, "criteria:"),
        )
    }
    let item_line = line_of(text, "id: " + id)
    if id == "" {
      return perr(
        "验收项 id 不得为空",
        if item_line > 0 {
          item_line
        } else {
          line_of_empty_key(text, "id")
        },
      )
    }
    if seen.contains(id) {
      return perr("验收项 id 重复：" + id, item_line)
    }
    seen.push(id)
    let desc = match m.get("desc") {
      Some(v) =>
        match scalar_text(v) {
          Some(s) => s
          None =>
            return perr(
              "验收项 " + id + " 的 desc 必须是字符串",
              item_line,
            )
        }
      None =>
        return perr("验收项 " + id + " 缺少必填字段 desc", item_line)
    }
    // `desc:`（值留空）走的是 `scalar_text(Null) = Some("")`，会被当成「给了 desc」。
    // 于是解析层放行、第二道门 `validate` 才报「缺少 desc」——那条错误没有行号，
    // 与规格 §5「结构错误必须带行号」相反，且措辞与解析层其它错误不同源。
    // 空 desc 在解析期就 fail-closed，错误形态与 §5 其余各行一致。
    if desc == "" {
      return perr("验收项 " + id + " 的 desc 不得为空", item_line)
    }
    let kind_name = match m.get("kind") {
      Some(v) =>
        match scalar_text(v) {
          Some(s) => s
          None =>
            return perr(
              "验收项 " + id + " 的 kind 必须是字符串",
              item_line,
            )
        }
      None =>
        return perr("验收项 " + id + " 缺少必填字段 kind", item_line)
    }
    // `kind:`（值留空）此前落到 `parse_kind("")`，报出「未知判据种类：」——
    // 冒号后什么都没有，既不说哪个验收项、也不说哪一行（`kind: ` 连行号都定位
    // 不到）。空值与「写了个不认识的种类」是两回事，错误必须分开且带行号。
    if kind_name == "" {
      return perr("验收项 " + id + " 的 kind 不得为空", item_line)
    }
    let kind = match parse_kind(kind_name) {
      Ok(k) => k
      Err(msg) => return perr(msg, line_of(text, "kind: " + kind_name))
    }
    let severity_name = match m.get("severity") {
      Some(v) =>
        match scalar_text(v) {
          Some(s) => s
          None =>
            return perr(
              "验收项 " + id + " 的 severity 必须是字符串",
              item_line,
            )
        }
      None =>
        return perr(
          "验收项 " + id + " 缺少必填字段 severity",
          item_line,
        )
    }
    // 与 kind 同源：空的 `severity:` 会报成「未知严重级别：」——名字是空的，
    // 维护者看不出是自己漏填还是拼错了。
    if severity_name == "" {
      return perr("验收项 " + id + " 的 severity 不得为空", item_line)
    }
    let severity = match parse_severity(severity_name) {
      Ok(s) => s
      Err(msg) => return perr(msg, line_of(text, "severity: " + severity_name))
    }
    let owner = match opt_scalar(m, "owner", id, item_line) {
      Ok(s) => s
      Err(outcome) => return outcome
    }
    let expires = match opt_scalar(m, "expires", id, item_line) {
      Ok(s) => s
      Err(outcome) => return outcome
    }
    let waiver_reason = match opt_scalar(m, "waiver_reason", id, item_line) {
      Ok(s) => s
      Err(outcome) => return outcome
    }
    if (expires == "") != (waiver_reason == "") {
      return perr(
        "豁免必须同时给出 expires 与 waiver_reason", item_line,
      )
    }
    // 豁免项必须有责任人：无 owner 的豁免是「无人认领的技术债」，
    // 到期无人销账、出事无人跟进——规格 §3.1 把它列为豁免项必填。
    if expires != "" && owner == "" {
      return perr(
        "豁免项必须给出 owner（到期由谁销账）", item_line,
      )
    }
    // `skip` 只认布尔字面量：`skip: "yes"` 在读取侧与「没写」难分，
    // 静默当 false 会让用户以为跳过了、实际判据照跑。
    let skip = match m.get("skip") {
      Some(@yaml.Yaml::Boolean(b)) => b
      Some(_) =>
        return perr(
          "验收项 " + id + " 的 skip 必须是布尔值",
          item_line,
        )
      None => false
    }
    if skip {
      // 阻断门不能被「自报不适用」绕过：要放行 blocker 请走带 owner 的豁免，
      // 这样「门禁被放过」永远有一个署名的责任人在账上（规格 §3.3）。
      if severity == @core.Severity::Blocker {
        return perr(
          "blocker 验收项不允许 skip（阻断门不能自报跳过，请用带 owner 的豁免）",
          item_line,
        )
      }
      if expires != "" {
        return perr(
          "验收项 " + id + " 的 skip 与豁免不能同时给出",
          item_line,
        )
      }
      if owner == "" {
        return perr(
          "验收项 " +
          id +
          " 的 skip 必须给出 owner（谁判定本条不适用）",
          item_line,
        )
      }
    }
    let spec_map = match m.get("spec") {
      Some(@yaml.Yaml::Map(sm)) => sm
      Some(_) =>
        return perr("验收项 " + id + " 的 spec 必须是映射", item_line)
      None =>
        return perr("验收项 " + id + " 缺少必填字段 spec", item_line)
    }
    let spec = match build_spec(kind, spec_map, text, id, item_line) {
      Ok(s) => s
      Err(outcome) => return outcome
    }
    criteria.push(@core.Criterion::{
      id,
      desc,
      severity,
      spec,
      owner,
      expires,
      waiver_reason,
      skip,
    })
  }
  ParseOutcome::Ok(@core.Contract::{ name, criteria, })
}

///|
/// 按判据种类填充 spec 字段；缺必填字段即返回带行号的解析错误。
fn build_spec(
  kind : @core.CriterionKind,
  sm : Map[String, @yaml.Yaml],
  text : String,
  id : String,
  item_line : Int32,
) -> Result[@core.CriterionSpec, ParseOutcome] {
  let base = @core.empty_spec(kind)
  let spec_unknown = unknown_keys(sm, spec_keys(kind))
  if spec_unknown.length() > 0 {
    return Err(
      perr(
        "验收项 " +
        id +
        " 的 spec 有未知字段：" +
        unknown_text(spec_unknown),
        line_of(text, spec_unknown[0] + ":"),
      ),
    )
  }
  match kind {
    @core.CriterionKind::Command => {
      let command = match sm.get("command") {
        Some(v) =>
          match string_array(v) {
            Some(a) => a
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 command 必须是字符串数组",
                  item_line,
                ),
              )
          }
        None =>
          return Err(perr("command 判据必须给出 command", item_line))
      }
      if command.length() == 0 {
        return Err(perr("command 判据必须给出 command", item_line))
      }
      let workdir = match opt_scalar(sm, "workdir", id, item_line) {
        Ok(s) => s
        Err(outcome) => return Err(outcome)
      }
      let expect_exit = match sm.get("expect_exit") {
        Some(v) =>
          match integer_of(v) {
            Some(i) => i
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 expect_exit 必须是整数",
                  item_line,
                ),
              )
          }
        None => 0
      }
      let stdout_contains = match
        opt_scalar(sm, "stdout_contains", id, item_line) {
        Ok(s) => s
        Err(outcome) => return Err(outcome)
      }
      let artifact = match opt_scalar(sm, "artifact", id, item_line) {
        Ok(s) => s
        Err(outcome) => return Err(outcome)
      }
      Ok(@core.CriterionSpec::{
        ..base,
        command,
        workdir,
        expect_exit,
        stdout_contains,
        artifact,
      })
    }
    @core.CriterionKind::File => {
      let path = match sm.get("path") {
        Some(v) =>
          match scalar_text(v) {
            Some(s) =>
              if s == "" {
                return Err(perr("file 判据必须给出 path", item_line))
              } else {
                s
              }
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 path 必须是字符串",
                  item_line,
                ),
              )
          }
        None => return Err(perr("file 判据必须给出 path", item_line))
      }
      let sha256 = match opt_scalar(sm, "sha256", id, item_line) {
        Ok(s) => s
        Err(outcome) => return Err(outcome)
      }
      let matches = match opt_scalar(sm, "matches", id, item_line) {
        Ok(s) => s
        Err(outcome) => return Err(outcome)
      }
      Ok(@core.CriterionSpec::{ ..base, path, sha256, matches, })
    }
    @core.CriterionKind::Http => {
      let url = match sm.get("url") {
        Some(v) =>
          match scalar_text(v) {
            Some(s) =>
              if s == "" {
                return Err(perr("http 判据必须给出 url", item_line))
              } else {
                s
              }
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 url 必须是字符串",
                  item_line,
                ),
              )
          }
        None => return Err(perr("http 判据必须给出 url", item_line))
      }
      let expect_status = match sm.get("expect_status") {
        Some(v) =>
          match integer_of(v) {
            Some(i) => i
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 expect_status 必须是整数",
                  item_line,
                ),
              )
          }
        None => 200
      }
      let expect_field = match opt_scalar(sm, "expect_field", id, item_line) {
        Ok(s) => s
        Err(outcome) => return Err(outcome)
      }
      Ok(@core.CriterionSpec::{ ..base, url, expect_status, expect_field, })
    }
    @core.CriterionKind::Metric => {
      let metric = match sm.get("metric") {
        Some(v) =>
          match scalar_text(v) {
            Some(s) =>
              if s == "" {
                return Err(perr("metric 判据必须给出 metric", item_line))
              } else {
                s
              }
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 metric 必须是字符串",
                  item_line,
                ),
              )
          }
        None => return Err(perr("metric 判据必须给出 metric", item_line))
      }
      // `compare` 缺省才是 `gte`；**给出但不是标量**必须 fail-closed。
      // 旧实现把 `compare: {gte: true}` 静默当成缺省 gte——比较方向被换成
      // 一个用户没写的值，判定照着 gte 跑，报告看不出任何异常（与 BUG-31 同类假 GREEN）。
      let compare = match sm.get("compare") {
        Some(v) =>
          match scalar_text(v) {
            Some(s) =>
              match parse_compare(s) {
                Ok(c) => c
                Err(msg) =>
                  return Err(perr(msg, line_of(text, "compare: " + s)))
              }
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 compare 必须是标量",
                  item_line,
                ),
              )
          }
        None => @core.CompareOp::Gte
      }
      let threshold = match sm.get("threshold") {
        Some(v) =>
          match double_of(v) {
            Some(d) => d
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 threshold 必须是数值",
                  item_line,
                ),
              )
          }
        None =>
          return Err(perr("metric 判据必须给出 threshold", item_line))
      }
      // 指标值从 `path` 指向的文本文件读取（首个数值字面量）。缺 path 过去能解析
      // 成功、直到运行时才判红「source-empty」——把可解析期就能报的配置错误
      // 推到执行期，契约看起来合法却注定拿不到值。这里提前 fail-closed。
      let path = match opt_scalar(sm, "path", id, item_line) {
        Ok(s) => s
        Err(outcome) => return Err(outcome)
      }
      if path == "" {
        return Err(
          perr(
            "metric 判据必须给出 path（指标取值来源文件）", item_line,
          ),
        )
      }
      Ok(@core.CriterionSpec::{ ..base, metric, compare, threshold, path, })
    }
    @core.CriterionKind::FileContent => {
      let path = match sm.get("path") {
        Some(v) =>
          match scalar_text(v) {
            Some(s) =>
              if s == "" {
                return Err(
                  perr("file-content 判据必须给出 path", item_line),
                )
              } else {
                s
              }
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 path 必须是字符串",
                  item_line,
                ),
              )
          }
        None =>
          return Err(perr("file-content 判据必须给出 path", item_line))
      }
      let contains = match opt_scalar(sm, "contains", id, item_line) {
        Ok(s) => s
        Err(outcome) => return Err(outcome)
      }
      let not_contains = match opt_scalar(sm, "not_contains", id, item_line) {
        Ok(s) => s
        Err(outcome) => return Err(outcome)
      }
      if contains == "" && not_contains == "" {
        return Err(
          perr(
            "file-content 判据必须给出 contains 或 not_contains", item_line,
          ),
        )
      }
      Ok(@core.CriterionSpec::{ ..base, path, contains, not_contains, })
    }
    @core.CriterionKind::CommandExists => {
      let program = match sm.get("program") {
        Some(v) =>
          match scalar_text(v) {
            Some(s) =>
              if s == "" {
                return Err(
                  perr("command-exists 判据必须给出 program", item_line),
                )
              } else {
                s
              }
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 program 必须是字符串",
                  item_line,
                ),
              )
          }
        None =>
          return Err(
            perr("command-exists 判据必须给出 program", item_line),
          )
      }
      Ok(@core.CriterionSpec::{ ..base, program, })
    }
    @core.CriterionKind::JsonPath => {
      let path = match sm.get("path") {
        Some(v) =>
          match scalar_text(v) {
            Some(s) =>
              if s == "" {
                return Err(perr("json-path 判据必须给出 path", item_line))
              } else {
                s
              }
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 path 必须是字符串",
                  item_line,
                ),
              )
          }
        None => return Err(perr("json-path 判据必须给出 path", item_line))
      }
      let json_path = match sm.get("json_path") {
        Some(v) =>
          match scalar_text(v) {
            Some(s) =>
              if s == "" {
                return Err(
                  perr("json-path 判据必须给出 json_path", item_line),
                )
              } else {
                s
              }
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 json_path 必须是字符串",
                  item_line,
                ),
              )
          }
        None =>
          return Err(perr("json-path 判据必须给出 json_path", item_line))
      }
      let expect_value = match sm.get("expect_value") {
        Some(v) =>
          match scalar_text(v) {
            Some(s) => s
            None =>
              return Err(
                perr(
                  "验收项 " + id + " 的 expect_value 必须是标量",
                  item_line,
                ),
              )
          }
        None =>
          return Err(
            perr("json-path 判据必须给出 expect_value", item_line),
          )
      }
      Ok(@core.CriterionSpec::{ ..base, path, json_path, expect_value, })
    }
  }
}

///|
/// 契约顶层的已知字段。
fn top_keys() -> Array[String] {
  ["name", "criteria"]
}

///|
/// 验收项条目的已知字段。
fn criterion_keys() -> Array[String] {
  [
    "id", "desc", "severity", "kind", "spec", "owner", "expires", "waiver_reason",
    "skip",
  ]
}

///|
/// 某类判据的 `spec` 里允许出现的字段。
///
/// 与 `build_spec` 的读取面必须逐项对齐——这里漏一个，那条参数就会被
/// 当成未知字段拒掉；这里多一个，拼错的字段就会重新变成静默忽略。
fn spec_keys(kind : @core.CriterionKind) -> Array[String] {
  match kind {
    @core.CriterionKind::Command =>
      ["command", "workdir", "expect_exit", "stdout_contains", "artifact"]
    @core.CriterionKind::File => ["path", "sha256", "matches"]
    @core.CriterionKind::Http => ["url", "expect_status", "expect_field"]
    @core.CriterionKind::Metric => ["metric", "compare", "threshold", "path"]
    @core.CriterionKind::FileContent => ["path", "contains", "not_contains"]
    @core.CriterionKind::CommandExists => ["program"]
    @core.CriterionKind::JsonPath => ["path", "json_path", "expect_value"]
  }
}

///|
/// 列出映射里不在允许集合中的键。
///
/// 为什么必须拦：`sha256x` 这类拼写错误会被 `sm.get("sha256")` 静默读成空串，
/// 于是「哈希必须匹配」悄悄降级成「文件存在即过」——判据口径改了而报告仍说通过，
/// 这是本项目最不能接受的一种假 GREEN。
fn unknown_keys(
  m : Map[String, @yaml.Yaml],
  allowed : Array[String],
) -> Array[String] {
  let out = []
  for k in m.keys() {
    if !allowed.contains(k) {
      out.push(k)
    }
  }
  out
}

///|
/// 把未知字段列表拼成人读文本。
fn unknown_text(unknown : Array[String]) -> String {
  let mut out = ""
  let mut first = true
  for k in unknown {
    if first {
      first = false
    } else {
      out = out + "、"
    }
    out = out + k
  }
  out
}

///|
/// 取可选标量字段：缺失返回空串，**非标量（映射 / 序列）返回解析错误**。
///
/// 非标量必须 fail-closed。旧实现把 `sha256: [abc]` / `matches: {x: y}` 静默读成
/// 空串——「哈希必须匹配」「内容必须含该模式」于是悄悄降级成「文件存在即过」，
/// 报告仍然说 pass。这和字段名拼错（BUG-21）是同一类假 GREEN：约束没生效，
/// 而契约看起来完全正常。
fn opt_scalar(
  sm : Map[String, @yaml.Yaml],
  key : String,
  id : String,
  item_line : Int32,
) -> Result[String, ParseOutcome] {
  match sm.get(key) {
    Some(v) =>
      match scalar_text(v) {
        Some(s) => Ok(s)
        None =>
          Err(
            perr(
              "验收项 " + id + " 的 " + key + " 必须是标量",
              item_line,
            ),
          )
      }
    None => Ok("")
  }
}

///|
/// 校验契约的结构性不变量：id 唯一、必填字段非空、判据必填参数齐全。
/// **返回全部违规项**而非首个——一次报清，避免逐条试错。
///
/// 与 `parse_contract` 的分工：解析层在构建期已经拦了这些错误；本函数是
/// 给**手工构造**的 `Contract`（测试、其它包）兜底的同一组不变量，两者口径必须一致
/// ——解析能做而 validate 不做，等于给绕过解析层留后门。
pub fn validate(contract : @core.Contract) -> Array[String] {
  let problems = []
  if contract.name == "" {
    problems.push("契约名不得为空")
  }
  if contract.criteria.length() == 0 {
    problems.push("契约至少需要一条验收项")
  }
  let seen = []
  for c in contract.criteria {
    if c.id == "" {
      problems.push("存在 id 为空的验收项")
    } else if seen.contains(c.id) {
      problems.push("验收项 id 重复：" + c.id)
    } else {
      seen.push(c.id)
    }
    if c.desc == "" {
      problems.push("验收项 " + c.id + " 缺少 desc")
    }
    if (c.expires == "") != (c.waiver_reason == "") {
      problems.push(
        "验收项 " +
        c.id +
        " 的豁免必须同时给出 expires 与 waiver_reason",
      )
    }
    if c.expires != "" && c.owner == "" {
      problems.push(
        "验收项 " +
        c.id +
        " 的豁免必须有 owner（到期由谁销账）",
      )
    }
    // `skip` 的三条不变量与解析层逐条对齐：解析能做而 validate 不做，
    // 等于给「手工构造 Contract」留后门（与豁免成对/owner 同一口径）。
    if c.skip {
      if c.severity == @core.Severity::Blocker {
        problems.push(
          "验收项 " +
          c.id +
          " 是 blocker 判据但被标了 skip（阻断门不能自报跳过，请用带 owner 的豁免）",
        )
      }
      if c.expires != "" {
        problems.push(
          "验收项 " + c.id + " 的 skip 与豁免不能同时给出",
        )
      }
      if c.owner == "" {
        problems.push(
          "验收项 " +
          c.id +
          " 的 skip 必须有 owner（谁判定本条不适用）",
        )
      }
    }
    match c.spec.kind {
      @core.CriterionKind::Command =>
        if c.spec.command.length() == 0 {
          problems.push(
            "验收项 " + c.id + " 是 command 判据但未给出 command",
          )
        }
      @core.CriterionKind::File =>
        if c.spec.path == "" {
          problems.push(
            "验收项 " + c.id + " 是 file 判据但未给出 path",
          )
        }
      @core.CriterionKind::Http =>
        if c.spec.url == "" {
          problems.push(
            "验收项 " + c.id + " 是 http 判据但未给出 url",
          )
        }
      @core.CriterionKind::Metric =>
        if c.spec.metric == "" {
          problems.push(
            "验收项 " + c.id + " 是 metric 判据但未给出 metric",
          )
        } else if c.spec.path == "" {
          problems.push(
            "验收项 " + c.id + " 是 metric 判据但未给出 path",
          )
        }
      @core.CriterionKind::FileContent =>
        if c.spec.path == "" {
          problems.push(
            "验收项 " + c.id + " 是 file-content 判据但未给出 path",
          )
        } else if c.spec.contains == "" && c.spec.not_contains == "" {
          problems.push(
            "验收项 " +
            c.id +
            " 是 file-content 判据但未给出 contains 或 not_contains",
          )
        }
      @core.CriterionKind::CommandExists =>
        if c.spec.program == "" {
          problems.push(
            "验收项 " +
            c.id +
            " 是 command-exists 判据但未给出 program",
          )
        }
      @core.CriterionKind::JsonPath =>
        if c.spec.path == "" {
          problems.push(
            "验收项 " + c.id + " 是 json-path 判据但未给出 path",
          )
        } else if c.spec.json_path == "" {
          problems.push(
            "验收项 " + c.id + " 是 json-path 判据但未给出 json_path",
          )
        }
    }
  }
  problems
}
