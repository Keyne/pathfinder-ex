defmodule Pathfinder.Topics.CacheTest do
  use Pathfinder.DataCase, async: false

  alias Pathfinder.Topics.Cache

  test "a saved level is returned on the next read" do
    children = [
      %{"name" => "Heading order", "summary" => "Use one h1.", "slug" => "heading-order"}
    ]

    assert Cache.get(21, "document-structure/headings") == nil

    assert {:ok, saved} =
             Cache.put(21, "document-structure/headings", "Nested headings.", children, :grok)

    assert saved.provider == "grok"
    assert Cache.get(21, "document-structure/headings") == saved

    assert Cache.map_for([21])[{21, "document-structure/headings"}].detail ==
             "Nested headings."
  end
end
