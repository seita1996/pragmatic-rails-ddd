open System.IO

type Equipment =
    | Available
    | OnLoan
    | Maintenance
    // NEW_STATE

let parse name =
    match name with
    | "Available" -> Available
    | "OnLoan" -> OnLoan
    | "Maintenance" -> Maintenance
    // NEW_PARSE
    | unexpected -> failwithf "unknown state %s" unexpected

let checkout state =
    match state with
    | Available -> true, OnLoan
    | other -> false, other

let label state =
    match state with
    | Available -> "available"
    | OnLoan -> "on_loan"
    | Maintenance -> "maintenance"
    // NEW_LABEL

let rows = File.ReadAllLines(fsi.CommandLineArgs.[1]) |> Array.skip 1
for row in rows do
    let parts = row.Split('\t')
    let state = parse parts.[0]
    let succeeded, after = checkout state
    let actual = [label state; sprintf "%b" succeeded; sprintf "%A" after]
    let expected = [parts.[1]; parts.[2]; parts.[3]]
    if expected <> actual then
        failwithf "MISMATCH:%s expected %A actual %A" parts.[0] expected actual
printfn "Behavior: %d shared cases passed" rows.Length
