// moon.mod —— MoonBit Acceptance 模块元数据
// 文档：https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// 加依赖：
//   moon add moonbitlang/x
//
// 注意：core 包必须零第三方依赖（js/native 双后端可编的前提）。

name = "vicTop-cw/moon-acceptance"

version = "0.1.17"

readme = "README.md"

repository = "https://github.com/vicTop-cw/moon-acceptance"

license = "Apache-2.0"

keywords = [
  "acceptance",
  "delivery",
  "contract",
  "evidence",
  "moonbit",
  "quality-gate",
]

preferred_target = "js"

description = "moon-acceptance: a declarative delivery-acceptance contract engine in MoonBit. Declarative criteria in, per-criterion verdicts with bound evidence out. Pure-function verdict core, pluggable evidence executors, JSON/Markdown/JUnit reports."

import {
  // core 包不依赖下列任何一项；仅适配层（contract/report/cli）使用。
  "moonbitlang/x@0.5.9",
  "moonbit-community/yaml@0.0.10",
}
