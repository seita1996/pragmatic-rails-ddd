category = Category.find_or_create_by!(name: "Presentation equipment")
location = Location.find_or_create_by!(name: "Main office")
Borrower.find_or_create_by!(name: "Employee", kind: "employee")
Borrower.find_or_create_by!(name: "Guest", kind: "guest")
%w[Projector Camera Tripod].each do |name|
  EquipmentItem.find_or_create_by!(name: name, category: category, location: location)
end
