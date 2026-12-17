# Architecture

## Why hybrid?

Rails Way は記述量と読みやすさを優先する。複雑でないカテゴリ等に repository や Result を追加しない。反対に、貸出の状態遷移を複数の ActiveRecord callback に分散させない。

```mermaid
flowchart TD
  Controller -->|catalog| AR[ActiveRecord CRUD]
  Controller -->|lending command| Workflow[LendingWorkflow]
  Workflow --> Domain[Lending::Operations]
  Workflow --> Port[Application Gateway port]
  Adapter[LendingGateway] -. implements .-> Port
  Adapter --> AR
  AR --> DB[(PostgreSQL: state + audit + outbox)]
  Poller[OutboxDispatcher] --> DB
  Poller --> Publisher[WisperEventPublisher]
  Publisher --> Consumer[RecordLendingNotification]
```

矢印は概ねソース依存を表す。実行時は Gateway が snapshot をロードし、Application に渡した block 内で Domain が判断する。戻った Outcome を DB に反映する。ポートは sig/lending.rbs の構造的インターフェース。Workflow は具体的な ActiveRecord や Wisper を参照しない。

- Controller: primitive な入力を境界の Input に変換、型付きの純粋な HTTP 変換が返した status/body を Rails で render。
- UseCase: 未検証の Input を操作別 command union（Checkout / Return 等）へ変換する。貸出と延長の period は LoanPeriod。Result.bind の成功時にのみ Gateway を呼び、構築と実行を分離。
- Domain: 状態型＋純粋な判断、結果に新状態とイベントを含める。返却そのものは OnLoan に対して全域関数。
- Adapter: 戻り値の Outcome を永続化。Failure のときは書き込まない。借り手行→備品行の順にロック。
- Event: 同一 transaction 内に状態・監査イベント・Outbox を記録。別の Dispatcher がコミット済み行を取得し Wisper へ配信する。Result の成功は通知成功を意味しない。[Outbox の配送セマンティクス](outbox.md) を参照。

高階関数は `LendingWorkflow.build(gateway, clock)` で生成する。この呼び出しでは I/O を起こさない。実行すると最新時刻と snapshot を取得する。標準 curry も runtime/typecheck 実験に含め、明示的な関数ファクトリとの比較を行う。部分適用と遅延評価は異なる概念である。

HTTP 変換は RBS の閉じた error union を case で分岐し Integer を返す（default を置かない）。型検査をすり抜けた未知の error は Response の実行時チェックで raise する。実際の error union への追加を一時ディレクトリで再現し、既存の presenter の修正漏れを検証する。既知の業務エラーと DB 例外・バグを無差別に同じ Result に変換しない。
