loan = Lending::Types::OnLoan.new(1, 2, 100, 200)
Lending::Operations.return_equipment(loan, nil, 150)
