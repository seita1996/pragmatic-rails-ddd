#load "../fsharp/Lending.fsx"
open System.IO
open Lending

let now = 1800000000L
let rows = File.ReadAllLines(Path.Combine(__SOURCE_DIRECTORY__, "checkout.tsv")) |> Array.skip 1
for row in rows do
    let fields = row.Split('\t')
    let name, kind, days = fields.[0], fields.[1], int fields.[2]
    let borrower = { Id = 2; Kind = if kind = "employee" then Employee else Guest }
    let reserved = if fields.[3] = "-" then None else Some (int fields.[3])
    let overdue = fields.[4] = "true"
    let result = period days |> Result.bind (fun validPeriod ->
        checkout maxDays (available 1) borrower validPeriod reserved overdue now)
    let actual =
        match result with
        | Ok outcome ->
            if dueAt outcome.Equipment <> now + int64 days * 86400L || outcome.ReservedFor <> None then
                failwithf "%s: incorrect success payload" name
            "ok"
        | Error InvalidPeriod -> "invalid_period"
        | Error OverdueLoan -> "overdue_loan"
        | Error Reserved -> "reserved"
    if actual <> fields.[5] then
        failwithf "%s: expected %s, got %s" name fields.[5] actual
printfn "F# checkout: %d shared cases passed" rows.Length
