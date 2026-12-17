type AvailableEquipment = private AvailableEquipment of int
type OnLoanEquipment = private OnLoanEquipment of int * int * int64 * int64
type Equipment =
    | Available of AvailableEquipment
    | OnLoan of OnLoanEquipment
    | Maintenance of int

type BorrowerKind = Employee | Guest
type Borrower = { Id: int; Kind: BorrowerKind }
type LoanPeriod = private LoanPeriod of int

type LendingError = InvalidPeriod | OverdueLoan | Reserved
type CheckoutOutcome = { Equipment: OnLoanEquipment; ReservedFor: int option }
type ReturnOutcome = { Equipment: AvailableEquipment; ReservedFor: int option }

let available id =
    if id <= 0 then invalidArg "id" "positive ID required"
    AvailableEquipment id

let period days =
    if days >= 1 && days <= 14 then Ok (LoanPeriod days)
    else Error InvalidPeriod

let maxDays kind =
    match kind with
    | Employee -> 14
    | Guest -> 3

// Same rule subset as Ruby: validity, overdue loan, reservation, guest limit.
// Default currying preserves the types of the remaining arguments.
let checkout (policy: BorrowerKind -> int) (AvailableEquipment id)
             (borrower: Borrower) (LoanPeriod days) reservedFor overdue (now: int64)
             : Result<CheckoutOutcome, LendingError> =
    if overdue then Error OverdueLoan
    elif reservedFor |> Option.exists ((<>) borrower.Id) then Error Reserved
    elif days > policy borrower.Kind then Error InvalidPeriod
    else
        Ok { Equipment = OnLoanEquipment(id, borrower.Id, now, now + int64 days * 86400L)
             ReservedFor = None }

let returnEquipment (OnLoanEquipment(id, _, _, _)) reservedFor : ReturnOutcome =
    { Equipment = AvailableEquipment id; ReservedFor = reservedFor }

let dueAt (OnLoanEquipment(_, _, _, due)) = due

let label equipment =
    match equipment with
    | Available _ -> "available"
    | OnLoan _ -> "on_loan"
    | Maintenance _ -> "maintenance"
