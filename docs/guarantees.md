# What is guaranteed?

| 性質 | 仕組み | 残る制約 |
|---|---|---|
| 型誤用 | RBS / Steep の検証対象 | Data の動的定義・アダプターは型境界。untyped や外部値で抜け得る |
| command の必須属性 | 入力の Result 検証 → 操作別 Data + LoanPeriod + RBS | 未検証の Input と domain command は別型。動的な型境界を実行時 constructor で補う |
| HTTP error mapping | error union と Integer 戻り値の Steep 検査 | Rails render 自体は検査外。未知エラーは Response の runtime guard で拒否 |
| LoanPeriod / OnLoan 不変条件 | コンストラクタの実行時検証 | 型だけでは範囲や日時関係を表せない |
| 不変データ | Data・凍結した LoanPeriod・scalar | freeze は深い不変性を保障しない |
| 純粋性 | 明示的な時刻、DB非依存の演算、ArchitectureTest | ヒューリスティックの禁止依存チェックは間接的/動的副作用を捕捉しない |
| 明示的失敗 | dry-monads の Success / Failure | Ruby は強制的な must-use や checked exception を付加しない。狭い syntactic lint で既知 call の非末尾破棄のみ補う |
| 競合 | PostgreSQL row lock、check constraint、FK | 別経路からの DB 更新、分散システム全般の問題は言語の型だけでは解決しない |
| 監査イベント | 同じ DB transaction | Outbox と retry でコミット後に配送。永続化された冪等キーによる重複処理防止。外部副作用の exactly once は保証しない |
| 変更容易性 | union と type-check probe | 実測を記録。網羅性が常に検出できるとは断言しない |

Rails やライブラリの挙動、RBS の記述と実際の Ruby の値は異なる層の問題。F# 等も副作用・例外・整数の任意範囲をすべて型で強制する言語ではない。比較においては静的型、デフォルトの不変性、評価戦略、DB トランザクションの各軸を混同しない。
