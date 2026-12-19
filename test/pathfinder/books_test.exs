defmodule Pathfinder.BooksTest do
  use Pathfinder.DataCase, async: false

  alias Pathfinder.Book
  alias Pathfinder.Book.Fallback
  alias Pathfinder.Books
  alias Pathfinder.Learners
  alias Pathfinder.Planning

  test "saves a catalog book, curation, expansion, markdown, and reopen" do
    learner = Learners.load_demo!() |> Planning.sync()
    path = Planning.present(learner).path
    tree = Book.from_path(learner.goal_text, path)

    {:ok, book} =
      Books.save_tree(learner.id, %{
        title: tree.title,
        goal: learner.goal_text,
        target_subject: "React.js",
        fingerprint:
          Book.fingerprint(learner.goal_text, Enum.map(path.steps, & &1.skill_id), "React.js"),
        nodes: tree.nodes
      })

    assert book.title =~ "React"
    assert Enum.any?(book.nodes, &(&1.kind == "chapter"))
    html = Enum.find(book.nodes, &(&1.title == "HTML"))
    assert html.summary =~ "HTML"

    {:ok, _} = Books.toggle_bookmark(book, html.path)
    {:ok, _} = Books.set_read(book, html.path, true)
    {:ok, _} = Books.put_notes(book, html.path, "Revise the skeleton.")
    {:ok, _} = Books.put_curated(book, html.path, "HTML is the document tree.")

    article =
      Fallback.expand(
        %{title: "HTML", summary: html.summary, skill_id: 21, path: "html"},
        2
      )

    {:ok, _} = Books.put_article(book, html.path, atomize(article), :fallback)

    reopened = Books.get(book.id)
    node = Enum.find(reopened.nodes, &(&1.path == html.path))
    assert node.bookmarked
    assert node.read
    assert node.notes =~ "skeleton"
    assert node.curated_text =~ "document tree"
    assert node.expansion_depth == 2

    markdown = Books.markdown(reopened, "all")
    assert markdown =~ "# "
    assert markdown =~ "HTML"
    assert markdown =~ "Worked example"

    bookmarked = Books.markdown(reopened, "bookmarked")
    assert bookmarked =~ "HTML"
    refute bookmarked =~ "CSS is"

    {:ok, opened} = Books.open(book.id, html.path)
    assert opened.last_node_path == html.path
    assert Books.list(learner.id) != []
  end

  test "progress counts read nodes" do
    nodes = [
      %{read: true, path: "a"},
      %{read: false, path: "b"}
    ]

    assert Book.progress(nodes) == %{read: 1, total: 2, percent: 50}
  end

  defp atomize(map) do
    %{
      level: map["level"],
      body: map["body"],
      example: map["example"],
      pitfalls: map["pitfalls"],
      check_question: map["check_question"],
      practice: map["practice"],
      references: map["references"],
      terms: map["terms"],
      sources: []
    }
  end
end
