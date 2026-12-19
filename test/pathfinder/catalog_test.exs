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

  test "match_name and search ignore case and surrounding space" do
    assert Catalog.match_name("  postgresql ").name == "PostgreSQL"
    assert Catalog.match_name("not a catalog skill") == nil
    names = Enum.map(Catalog.search("java"), & &1.name)
    assert "Java" in names
    assert "JavaScript" in names
  end
end
