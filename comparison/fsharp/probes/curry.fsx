#load "../Lending.fsx"
open Lending

let partiallyApplied = checkout maxDays (available 1)
let invalid = partiallyApplied 42
