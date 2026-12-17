#load "../Lending.fsx"
open Lending

// Simulate adding a union case without updating a consumer.
type ExpandedEquipment = Existing of Equipment | Disposed
let labelExpanded (equipment: ExpandedEquipment) =
    match equipment with
    | Existing value -> label value
