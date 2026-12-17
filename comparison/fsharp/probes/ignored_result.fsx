#load "../Lending.fsx"
open Lending

let proceed () =
    period 0
    "success"
printfn "%s" (proceed ())
