require "spec_helper"

describe "images" do
  let(:images) { database[:images] }

  def create_image_with_thumbnail(target_id, target_type)
    attrs = {target_id: target_id, target_type: target_type, filename: "image.png"}
    id = images.insert(attrs)
    images.insert(attrs.merge(parent_id: id, thumbnail: true))
    id
  end

  def create_target(table)
    case table
    when :models
      FactoryBot.create(:leihs_model).id
    when :options
      database[:options].insert(
        inventory_pool_id: FactoryBot.create(:inventory_pool).id,
        product: "Option"
      )
    when :model_groups
      database[:model_groups].insert(
        type: "Category",
        name: "Category",
        created_at: Time.now,
        updated_at: Time.now
      )
    end
  end

  {
    models: "Model",
    options: "Option",
    model_groups: "ModelGroup"
  }.each do |table, target_type|
    context "of #{table}" do
      let(:target_id) { create_target(table) }
      let(:other_id) { create_target(table) }
      let(:target) { database[table].where(id: target_id) }

      before do
        @image_id = create_image_with_thumbnail(target_id, target_type)
        create_image_with_thumbnail(other_id, target_type)
      end

      it "are deleted with the target, others are kept" do
        target.delete

        expect(images.where(target_id: target_id).count).to eq 0
        expect(images.where(target_id: other_id).count).to eq 2
      end

      if table != :model_groups
        it "are deleted with the target when used as cover" do
          target.update(cover_image_id: @image_id)
          target.delete

          expect(target.count).to eq 0
          expect(images.where(target_id: target_id).count).to eq 0
        end
      end
    end
  end
end
