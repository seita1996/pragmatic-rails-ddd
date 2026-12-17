class EquipmentItemsController < CrudController
  # Destruction is not plain metadata CRUD: never remove a live loan/reservation.
  def destroy
    item = record
    item.with_lock do
      if item.state != "available" || item.reserved_for_id
        render json: { error: "equipment_in_use" }, status: :conflict
      else
        item.destroy!
        head :no_content
      end
    end
  end

  private

  def model = EquipmentItem
  # State, borrower, reservation, version and deadlines are not mass-assignable.
  def attributes
    params.require(:equipment_item).permit(:name, :description, :category_id, :location_id)
  end
end
