require "spec_helper"

describe "delegation" do
  it "raises when responsible user of a delegation is a delegation" do
    delegation = FactoryBot.create(:delegation)
    expect {
      FactoryBot.create(:delegation, responsible_user: delegation)
    }.to raise_error(/Responsible user of a delegation can't be a delegation/)
  end

  it "raises when name is blank" do
    d = FactoryBot.create(:delegation)
    expect { d.update(firstname: nil) }.to raise_error(/A delegation must have a name/)
  end

  it "raises when responsible user is null" do
    d = FactoryBot.create(:delegation)
    expect { d.update(delegator_user_id: nil) }.to raise_error(/A delegation must have a reponsible user/)
  end

  context "updates irt the responsible user" do
    it "creation of a delegation must create a member for the responsible user also" do
      d = FactoryBot.create(:delegation)
      expect(d.members).to include d.responsible_user
    end

    it "update of responsible user must update the members accordingly" do
      d = FactoryBot.create(:delegation)
      old_ru = d.responsible_user
      new_ru = FactoryBot.create(:user)
      d.responsible_user = new_ru
      d.save
      expect(d.responsible_user).to eq new_ru
      expect(d.members).to include new_ru
      expect(d.members).not_to include old_ru
      expect(d.members.count).to eq 1
    end

    it "change of the responsible user to someone who is already member of the delegation" do
      d = FactoryBot.create(:delegation)
      old_ru = d.responsible_user
      new_ru = FactoryBot.create(:user)
      d.add_member(new_ru)
      d.responsible_user = new_ru
      d.save
      expect(d.responsible_user).to eq new_ru
      expect(d.members).to include new_ru
      expect(d.members).not_to include old_ru
      expect(d.members.count).to eq 1
    end

    it "delete of a member who is also responsible user is not allowed" do
      d = FactoryBot.create(:delegation)
      d.add_member(FactoryBot.create(:user))
      expect { d.remove_member(d.responsible_user) }.to raise_error(
        /One cannot delete a member of a delegation if he is also the responsible user/
      )
    end
  end

  context "cleanup on membership loss" do
    let(:pool) { FactoryBot.create(:inventory_pool) }
    let(:delegation) { FactoryBot.create(:delegation) }
    let(:user) { FactoryBot.create(:user) }
    let(:group) { FactoryBot.create(:group, name: Faker::Team.name) }

    def create_session(user, delegation)
      FactoryBot.create(:user_session,
        user_id: user.id,
        delegation_id: delegation.id,
        authentication_system_id: "password")
    end

    def create_reservation(user, delegation, status)
      FactoryBot.create(:reservation,
        user_id: delegation.id,
        delegated_user_id: user.id,
        inventory_pool_id: pool.id,
        status: status)
    end

    def sessions(user, delegation)
      database[:user_sessions]
        .where(user_id: user.id, delegation_id: delegation.id)
    end

    def reservations(user, delegation, status)
      database[:reservations]
        .where(user_id: delegation.id, delegated_user_id: user.id, status: status)
    end

    def add_direct_member(user, delegation)
      database[:delegations_direct_users]
        .insert(user_id: user.id, delegation_id: delegation.id)
    end

    def remove_direct_member(user, delegation)
      database[:delegations_direct_users]
        .where(user_id: user.id, delegation_id: delegation.id).delete
    end

    def add_group(group, delegation)
      database[:delegations_groups]
        .insert(group_id: group.id, delegation_id: delegation.id)
    end

    def setup_data(user, delegation)
      create_session(user, delegation)
      create_reservation(user, delegation, "unsubmitted")
    end

    def expect_cleaned(user, delegation)
      expect(sessions(user, delegation).count).to eq 0
      expect(reservations(user, delegation, "unsubmitted").count).to eq 0
    end

    def expect_untouched(user, delegation)
      expect(sessions(user, delegation).count).to eq 1
      expect(reservations(user, delegation, "unsubmitted").count).to eq 1
    end

    it "removing a direct member deletes their sessions and unsubmitted reservations" do
      other_user = FactoryBot.create(:user)
      other_delegation = FactoryBot.create(:delegation)
      add_direct_member(user, delegation)
      add_direct_member(other_user, delegation)
      add_direct_member(user, other_delegation)
      setup_data(user, delegation)
      setup_data(other_user, delegation)
      setup_data(user, other_delegation)
      create_reservation(user, delegation, "approved")

      remove_direct_member(user, delegation)

      expect_cleaned(user, delegation)
      expect(reservations(user, delegation, "approved").count).to eq 1
      expect_untouched(other_user, delegation)
      expect_untouched(user, other_delegation)
    end

    it "removing a direct member who is still a group member does nothing" do
      add_direct_member(user, delegation)
      FactoryBot.create(:group_user, group_id: group.id, user_id: user.id)
      add_group(group, delegation)
      setup_data(user, delegation)

      remove_direct_member(user, delegation)

      expect_untouched(user, delegation)
    end

    it "removing a group from the delegation cleans up its users" do
      FactoryBot.create(:group_user, group_id: group.id, user_id: user.id)
      add_group(group, delegation)
      setup_data(user, delegation)

      database[:delegations_groups]
        .where(group_id: group.id, delegation_id: delegation.id).delete

      expect_cleaned(user, delegation)
    end

    it "removing a user from a group of the delegation cleans up" do
      FactoryBot.create(:group_user, group_id: group.id, user_id: user.id)
      add_group(group, delegation)
      setup_data(user, delegation)

      database[:groups_users]
        .where(group_id: group.id, user_id: user.id).delete

      expect_cleaned(user, delegation)
    end

    it "deleting the user cascades without error" do
      add_direct_member(user, delegation)
      create_session(user, delegation)

      expect { database[:users].where(id: user.id).delete }.not_to raise_error
      expect(sessions(user, delegation).count).to eq 0
    end
  end

  context "unprotect on losing last pool" do
    let(:pool) { FactoryBot.create(:inventory_pool) }
    let(:other_pool) { FactoryBot.create(:inventory_pool) }
    let(:delegation) { FactoryBot.create(:delegation, pool_protected: true) }

    def add_to_pool(delegation, pool)
      database[:direct_access_rights]
        .insert(user_id: delegation.id, inventory_pool_id: pool.id, role: "customer")
    end

    def remove_from_pool(delegation, pool)
      database[:direct_access_rights]
        .where(user_id: delegation.id, inventory_pool_id: pool.id).delete
    end

    def protected?(delegation)
      database[:users].where(id: delegation.id).get(:pool_protected)
    end

    it "removing the last pool unprotects the delegation" do
      add_to_pool(delegation, pool)
      remove_from_pool(delegation, pool)
      expect(protected?(delegation)).to be false
    end

    it "removing a pool while others remain keeps protection" do
      add_to_pool(delegation, pool)
      add_to_pool(delegation, other_pool)
      remove_from_pool(delegation, pool)
      expect(protected?(delegation)).to be true
    end

    it "deleting the last pool unprotects the delegation" do
      add_to_pool(delegation, pool)
      database[:inventory_pools].where(id: pool.id).delete
      expect(protected?(delegation)).to be false
    end

    it "deleting the delegation cascades without error" do
      add_to_pool(delegation, pool)
      expect { database[:users].where(id: delegation.id).delete }.not_to raise_error
      expect(database[:users].where(id: delegation.id).count).to eq 0
    end
  end
end
