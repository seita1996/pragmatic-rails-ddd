#load "Lending.fsx"
open Lending

let assertEqual expected actual =
    if expected <> actual then failwithf "expected %A; actual %A" expected actual

let unwrap result =
    match result with
    | Ok value -> value
    | Error error -> failwithf "unexpected error %A" error

let item = available 1
let guest = { Id = 2; Kind = Guest }
let employee = { Id = 3; Kind = Employee }
let now = 1800000000L
let configured = checkout maxDays item
let days n = period n |> unwrap

assertEqual (Error InvalidPeriod) (period 0)
assertEqual (Error InvalidPeriod) (period 15)
assertEqual (Error InvalidPeriod) (configured guest (days 4) None false now)
assertEqual (Error Reserved) (configured guest (days 2) (Some employee.Id) false now)
assertEqual (Error OverdueLoan) (configured guest (days 2) None true now)
let loan = configured guest (days 3) (Some guest.Id) false now |> unwrap
assertEqual (now + 3L * 86400L) (dueAt loan.Equipment)
assertEqual None loan.ReservedFor
assertEqual "on_loan" (label (OnLoan loan.Equipment))
let returned = returnEquipment loan.Equipment (Some employee.Id)
assertEqual item returned.Equipment
assertEqual (Some employee.Id) returned.ReservedFor

// Partial application is not general laziness or memoization.
let mutable calls = 0
let policy kind =
    calls <- calls + 1
    maxDays kind
let deferred = checkout policy item
assertEqual 0 calls
deferred employee (days 14) None false now |> unwrap |> ignore
deferred employee (days 14) None false now |> unwrap |> ignore
assertEqual 2 calls
printfn "F# functional core: 12 assertions passed"
