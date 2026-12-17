class BorrowersController < CrudController
  private

  def model = Borrower
  def attributes = params.require(:borrower).permit(:name, :kind)
end
