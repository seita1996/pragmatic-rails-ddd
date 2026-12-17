state = Lending::Types::Available.new(1)
snapshot = Lending::Types::Snapshot.new(state, nil, nil, false)
input = LendingWorkflow::Input.new(:checkout, 1, 2, 3)
Lending::Operations.decide(snapshot, input, 100)
