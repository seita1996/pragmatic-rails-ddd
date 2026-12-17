# ADR 0001: 複雑な業務だけに関数型DDDを適用する

Status: Accepted (prototype)

Rails の CRUD まで UseCase/Repository/Result を通す案、全処理を ActiveRecord callback / validation に置く案、両者を分離する案を比較した。3番目を選ぶ。

前者はマスタ CRUD に余計な抽象化を増やし、後者は貸出の状態遷移と副作用が読みにくくなる。業務ルールが複雑になった境界には、型・純粋な演算・Result・ドメインイベントを追加する。ただし型安全性が薄れる curry や DSL を盲目的に採用せず、明示的な関数ファクトリも使う。どの変更に対して修正箇所が増減するかを experiments で観測する。

Rails/DB/外部通知に依存しないドメイン演算をテスト可能にする代わり、モデルの mapping と RBS 定義が増える。サンプルの型定義を他の Rails プロジェクトへそのまま強制することは目的ではない。
