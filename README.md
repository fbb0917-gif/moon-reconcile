# Moon Reconcile · 离线三表对账

把**应收订单、退款明细、实际回款**按订单号核成一份 JSON 报告。它区分一单分笔回款、部分退款、重复导出、同号冲突和无法归属的流水，并保留每一行结果的来源行号。仓库样例均为合成数据，不包含客户数据。

## 快速试跑

发行包包含已编译的 `dist/moon-reconcile.cjs` 时，只需 Node.js 22+；**不需要 MoonBit、npm install、网络或 API 密钥**。

```text
node dist/moon-reconcile.cjs examples/synthetic/orders.csv examples/synthetic/refunds.csv examples/synthetic/receipts.csv
```

此命令适用于 Bash / PowerShell；本次在 Linux + Node.js v24.24.0 复验，未在 Windows 实机验收。输出默认写到标准输出。非零退出码 2 只代表**无法读取或解析输入**；成功生成含异常的报告仍返回 0，请检查 `issues` 和各行 `status`，不得把 0 当成“全数对上”。

## 数据格式

UTF-8（可含 BOM），逗号分隔，表头和列顺序须完全一致。支持 LF / CRLF / CR、带引号的逗号或换行及双引号转义。真正空白行被跳过，但保留物理行号；第 1 行是表头，跨行记录按起始物理行计。

| 文件 | 精确表头 |
|---|---|
| 订单 | `order_id,amount_cents` |
| 退款 | `refund_id,order_id,amount_cents` |
| 回款 | `receipt_id,order_id,amount_cents` |

标识符区分大小写，字段首尾空白会剥离，内部字符不更改。金额为非负的整数分（例：`1080` = 10.80 元）；不接受小数、符号、货币格式或自动汇率。单笔与各项汇总应不超过 9,007,199,254,740,991 分（保证 JSON 数字可无损消费）。输入金额超范围按坏行隔离；累加或最终差值超范围时标记 `overflow` 并将相关汇总与差额置 `null`，不输出看似有效的截断值。

## 对账口径

- `expected_cents = order_cents - refund_cents`；`difference_cents = receipt_cents - expected_cents`。零为 `balanced`，负为 `short`，正为 `over`。
- 同一业务编号、同归属订单、同金额的重复行只计一笔，标记 `exact_duplicate` 并保留所有行号。相同编号但金额或归属不同，或同号组含无效值，整组隔离并标记 `conflicting_duplicate`。
- 错列数、缺标识、无效金额为 `invalid_row`；能认出的受影响订单为 `needs_review`。可解析但无订单归属的交易单独报 `orphan_refund` / `orphan_receipt`，不造订单、不计入任何订单。
- 超额退款标记 `refund_exceeds_order`；所有有冲突、相关坏行、超额退款或溢出的订单优先显示 `needs_review`。该状态下的数值只是未隔离、已计入部分在当前规则下的读数，**不是最终结算金额**。
- `order_rows`、`refund_rows`、`receipt_rows` 是对应原文件里的物理起始行。行引用包含过滤/冲突记录，用来回查，不意味这些记录都进了金额。报告按订单号排序；诊断含 `source`、`rows`、`id`、`order_ids`。
- 这是单币种的文件级对账工具；退款列是应收抵减，回款表应是同口径实收，不要再把退款写成它的负收入。对账期间/币种、平台手续费、换汇、推定匹配、合并付款和手动冲销均不是当前范围。

### 合成样例

订单 O-001 应收 ¥100，部分退款 ¥20，两笔回款 ¥50 + ¥30。本地表还重复导出了一条 ¥30，只计一次，差额为零；重复记录仍可追溯到回款表第 3、4 行。样例同时记录少收 ¥5、多收 ¥1、同号退款冲突和一笔孤立回款。完整结果在 `examples/synthetic/expected.json`，示例数字只用于验证工具。

## 从源码复现

需要 MoonBit 官方工具链（实测 moon 0.1.20261218 / moonc v1.0.0-rc3+59b6157b9）及 Node.js。核心对账、CSV 解析、JSON 结果均由 MoonBit 实现，无第三方运行时依赖。文件 I/O 和 stderr 输出由 CLI 中的 Node 内置接口负责。

```text
moon check --deny-warn
moon test --target js --deny-warn
moon run cmd/main -- examples/synthetic/orders.csv examples/synthetic/refunds.csv examples/synthetic/receipts.csv
node scripts/package-cli.mjs
node scripts/smoke.mjs dist/moon-reconcile.cjs
```

库入口是 `reconcile(orders_csv, refunds_csv, receipts_csv) -> Result[Json, String]`，参数为 CSV 文本，不需要把文件路径或 I/O 能力交给库。示例可用于门店对账、电商退款对账以及分笔付款核对，不暴露实际客户记录。

GitHub Actions 配置在 Linux 和 Windows 上执行检查、测试和打包冒烟验证。源码以 [MIT 许可证](LICENSE) 提供。
