defmodule Pathfinder.CatalogTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Catalog

  test "loads every starter-kit skill" do
    assert MapSet.size(Catalog.ids()) == 100
    assert Catalog.fetch!(9).name == "React.js"
    assert Catalog.fetch!(9).parent_id == 7
  end

  test "taxonomy parents point at skills in the catalog" do
    for skill <- Catalog.skills() do
      parent = skill.parent_id
      assert parent == nil or Catalog.known?(parent)
    end
  end
end
