#load "../Lending.fsx"
open Lending

let proceed () =
    period 0 |> ignore
    "success"
printfn "%s" (proceed ())
