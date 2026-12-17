# Change experiment: 同じ状態追加を3方式に適用

「型があると変更しやすい」はどの条件で成り立つか。貸出アプリの一部だけを同じ仕様に揃え、Rails Way (ActiveRecord enum + モデルメソッド)、Ruby Functional DDD (Data + RBS + Steep)、F# (discriminated union) で比較する。三つの完全なアプリを開発する実験ではない。

## 仕様と操作

既存状態は Available / OnLoan / Maintenance。新たに Disposed を追加する。各状態の表示ラベルを返し、Available のみ checkout が成功して OnLoan へ移る。それ以外では拒否して状態を変えない。Disposed のラベルは disposed。

[共通の TSV](../comparison/change/cases.tsv) を3実装が直接読み、ラベル、checkout の可否、結果の状態を比較する。通常アプリの DB schema、データ、コードには Disposed を追加しない。

1. **baseline**: 3状態の実装と3ケースが通る。
2. **stale**: 状態定義（必要な RBS と入力パーサを含む）だけ追加する。ラベルの実装は変更しない。checkout はどの実装も明示的に Available のみを許可しているので修正しない。
3. **fixed**: ラベルに Disposed の分岐を追加し4ケースが通ることを確認する。

`verify.py` は元ファイルを一時ディレクトリへ複製し、明示的な marker だけを書き換える。Rails は PostgreSQL の session-local な temporary table に書き込み、checkout 後に reload する。通常のアプリ schema を変更しない。Ruby の純粋な実装は新しい state value を返す。

```sh
RAILS_ENV=test python3 comparison/change/verify.py ruby
python3 comparison/change/verify.py fsharp
```

## 検証条件

| 項目 | Rails Way | Ruby + RBS/Steep | F# |
|---|---|---|---|
| baseline | 実行テスト成功 | 型検査・実行テスト成功 | コンパイル・実行成功 |
| stale のラベル | 実行テストで nil を検出 | Steep の MethodBodyTypeMismatch と実行テストで nil を検出 | FS0025（非網羅 match、警告をエラー化） |
| checkout の修正 | 不要 | 不要 | 不要 |
| fixed | 4ケース成功 | 型検査と4ケース成功 | コンパイルと4ケース成功 |

[初回の全成功ログ](https://github.com/seita1996/pragmatic-rails-ddd/actions/runs/50045403085) で表の条件をすべて実測した。Steep は Ruby の label の戻り値 String | nil と、HTTP error_status の Integer | nil の不整合を指摘し、F# は FS0025 を出した。失敗するだけでは検出成功としない。Ruby では期待したファイルの診断、実行時には Disposed の label だけの不一致、F# では FS0025 と Disposed の言及を要求する。環境エラーや別の不一致は失敗とする。

Rails Way の例は典型的な ActiveRecord enum で、静的解析を適用しない比較条件。Rails でも exhaustive な型定義や、ラベルを enum から機械的に生成する方式なら違う結果になり得る。ここでは三方式すべてに同じ手書きのラベル consumer を持たせ、将来の変更に対してどの検証が漏れを教えるかを観測する。記述量や修正時間の一般化、Rails Way 全般の優劣は主張しない。

Ruby + RBS は状態クラスと RBS の両方に新しい状態を記述する必要がある。RBS を更新し忘れれば検査が新しい runtime 状態を把握しない。F# の union は一箇所の宣言から consumer の不完全な match を検出する。ただし失敗の検出は警告と設定に依存する。guard が安全に新状態を扱える場合は三実装とも consumer の修正が不要となり、型による網羅性検査をすべてに要求する必要はない。

## 実際の HTTP error union の変更

同じスクリプトの Ruby 側は、実際の `sig/lending.rbs` と presenter を一時ディレクトリに複製し、baseline の Steep を実行した後に `:new_business_error` だけを加える。変更し忘れた本物の `error_status` が Integer ではなく Integer | nil になることを Steep が診断するかを確認する。default で raise する case では静的検査で修正漏れを見つけにくいため、閉じた union の分岐を全列挙し、未知の実行時値は Response の constructor で拒否する設計とした。

未知の値が untyped 境界から入る可能性は残る。この実験は RBS 更新と型チェックが実際に行われる条件での観測である。

## コマンド境界

`LendingWorkflow::Input` は入力側の広い表現で、未検証の値を含み得る。 `LendingWorkflow.validate` を経由した `Lending::command` は Checkout / ExtendLoan / Reserve / CancelReservation / Return / StartMaintenance / FinishMaintenance の union。Checkout と ExtendLoan は LoanPeriod と borrower_id を必須とし、Return には period や borrower_id が存在しない。失敗は `Result` として gateway 呼び出し前に処理し、構造的に不正な組み合わせをドメインに持ち込まない。

型保証は Data の手書き RBS とスマートコンストラクタに依存する。値域、ID の整合、時刻、予約と状態の関係はすべて型だけでは強制できず、DB や runtime guard、状態遷移テストを併用する。実際のアプリに対しても、gateway の誤った ID の組み合わせは想定外の例外とする。

## 既存の貸出実装に対する共通ケース

状態追加実験は隔離した小さなモデルであるため、現行アプリと F# の checkout が同じ意味論を持つかは別に検証する。[共通の14ケース](../comparison/shared/checkout.tsv) を Ruby の LendingWorkflow.validate / Operations.decide と F# の Lending.fsx へ渡し、日数境界、予約、延滞、複数の失敗条件の優先順、成功時の期限と予約の消費を照合する。全業務操作の同値性証明ではない。

```sh
bundle exec ruby comparison/shared/check_ruby.rb
dotnet fsi --nologo --warnaserror+ --exec comparison/shared/CheckFsharp.fsx
```
