defmodule Pathfinder.WikipediaTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Wikipedia

  test "a summary becomes a canonical article and a disambiguation is dropped" do
    http = fn url ->
      cond do
        String.contains?(url, "Cascade") ->
          {:ok, %{status: 200, body: %{"type" => "disambiguation", "title" => "Cascade"}}}

        String.contains?(url, "Missing") ->
          {:ok,
           %{
             status: 404,
             body: %{"type" => "https://mediawiki.org/wiki/HyperSwitch/errors/not_found"}
           }}

        true ->
          {:ok,
           %{
             status: 200,
             body: %{
               "type" => "standard",
               "title" => "CSS",
               "extract" => "Cascading Style Sheets (CSS) is a style sheet language.",
               "content_urls" => %{
                 "desktop" => %{"page" => "https://en.wikipedia.org/wiki/CSS"}
               },
               "thumbnail" => %{
                 "source" =>
                   "https://upload.wikimedia.org/wikipedia/commons/thumb/d/d5/CSS3_logo.svg/40px-CSS3_logo.svg.png"
               }
             }
           }}
      end
    end

    assert Wikipedia.resolve_titles(["CSS", "Cascade", "Missing", "CSS"], http: http) == [
             %{
               title: "CSS",
               url: "https://en.wikipedia.org/wiki/CSS",
               extract: "Cascading Style Sheets (CSS) is a style sheet language.",
               thumbnail:
                 "https://upload.wikimedia.org/wikipedia/commons/thumb/d/d5/CSS3_logo.svg/40px-CSS3_logo.svg.png"
             }
           ]
  end

  test "a failed lookup does not invent an article" do
    assert Wikipedia.resolve_titles(["HTML"], http: fn _url -> {:error, :offline} end) == []

    link = Wikipedia.search_link("Document skeleton")
    assert link.title == "Search Wikipedia for Document skeleton"
    assert link.url == "https://en.wikipedia.org/wiki/Special:Search?search=Document+skeleton"
    assert link.extract == nil
  end
end
