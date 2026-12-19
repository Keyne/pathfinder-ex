defmodule Pathfinder.Docs do
  @moduledoc """
  Read-only public docs. Only published books appear. Personal notes never
  leave the studio.
  """

  import Ecto.Query

  alias Pathfinder.Accounts
  alias Pathfinder.Accounts.Tenant
  alias Pathfinder.Book
  alias Pathfinder.Books
  alias Pathfinder.Learners.Book, as: BookRow
  alias Pathfinder.Repo

  @spec primary_tenant() :: Tenant.t() | nil
  def primary_tenant do
    slug =
      Application.get_env(:pathfinder, :primary_docs_tenant_slug) ||
        blank(System.get_env("PRIMARY_DOCS_TENANT_SLUG"))

    case slug do
      nil -> first_published_tenant()
      slug -> Accounts.get_tenant_by_slug(slug) || first_published_tenant()
    end
  end

  @spec tenant_for(String.t() | nil) :: Tenant.t() | nil
  def tenant_for(nil), do: primary_tenant()
  def tenant_for(slug) when is_binary(slug), do: Accounts.get_tenant_by_slug(slug)

  @spec list_published(Tenant.t()) :: [BookRow.t()]
  def list_published(%Tenant{id: tenant_id}) do
    BookRow
    |> where([book], book.tenant_id == ^tenant_id and book.published == true)
    |> order_by([book], asc: book.display_order, asc: book.title, asc: book.id)
    |> Repo.all()
    |> Repo.preload([:nodes, :articles])
  end

  @spec grouped_published(Tenant.t(), String.t()) :: [{String.t(), [BookRow.t()]}]
  def grouped_published(%Tenant{} = tenant, query \\ "") do
    tenant
    |> list_published()
    |> Enum.filter(&matches_query?(&1, query))
    |> Enum.group_by(&category_label/1)
    |> Enum.sort_by(fn {category, _} -> category end)
  end

  @spec get_published(Tenant.t(), String.t()) :: BookRow.t() | nil
  def get_published(%Tenant{id: tenant_id}, slug) when is_binary(slug) do
    case Repo.get_by(BookRow, tenant_id: tenant_id, slug: slug, published: true) do
      nil -> nil
      book -> Repo.preload(book, [:nodes, :articles])
    end
  end

  @spec search(Tenant.t(), String.t()) :: [map()]
  def search(%Tenant{} = tenant, query) do
    needle = query |> to_string() |> String.trim() |> String.downcase()

    tenant
    |> list_published()
    |> Enum.flat_map(fn book ->
      nodes = Books.node_maps(book)

      book_hit =
        if needle == "" or matches_query?(book, needle) do
          [%{kind: :book, book: book, node: nil, title: book.title, href_slug: book.slug}]
        else
          []
        end

      node_hits =
        nodes
        |> Enum.filter(&node_matches?(&1, needle))
        |> Enum.map(fn node ->
          %{kind: :node, book: book, node: node, title: node.title, href_slug: book.slug}
        end)

      book_hit ++ node_hits
    end)
  end

  @spec page(BookRow.t(), String.t() | nil) :: map() | nil
  def page(%BookRow{} = book, node_path) do
    nodes = book |> Books.node_maps() |> Enum.map(&public_node/1)
    flat = Book.flatten(nodes)
    articles = Books.articles_by_path(book)
    path = node_path || first_path(flat)
    current = Enum.find(flat, &(&1.path == path))

    if current do
      {prev, next} = Book.neighbors(flat, current.path)
      article_map = Map.get(articles, current.path, %{})

      %{
        book: book,
        nodes: nodes,
        flat: flat,
        current: current,
        prev: prev,
        next: next,
        crumbs: crumbs(nodes, current),
        body: public_body(current, article_map),
        outline: outline(current, article_map),
        reading_minutes: reading_minutes(current, article_map),
        level: current.expansion_depth || 1,
        updated_at: book.updated_at
      }
    end
  end

  @spec public_body(map(), map()) :: map()
  def public_body(node, articles) do
    curated = String.trim(node.curated_text || "")
    summary = node.summary || ""
    depth = node.expansion_depth || 1
    article2 = Map.get(articles, 2)
    article3 = Map.get(articles, 3)

    %{
      lead: if(curated == "", do: summary, else: curated),
      summary: summary,
      curated?: curated != "",
      article2: if(depth >= 2, do: article2, else: nil),
      article3: if(depth >= 3, do: article3, else: nil),
      sources: public_sources(node, article2, article3)
    }
  end

  defp public_node(node) do
    node
    |> Map.drop([:notes, :bookmarked, :read])
    |> Map.put(:notes, "")
  end

  defp first_published_tenant do
    tenant_id =
      Repo.one(
        from(book in BookRow,
          where: book.published == true and not is_nil(book.tenant_id),
          order_by: [asc: book.tenant_id],
          limit: 1,
          select: book.tenant_id
        )
      )

    if tenant_id, do: Repo.get(Tenant, tenant_id)
  end

  defp matches_query?(_book, ""), do: true

  defp matches_query?(book, query) do
    needle = String.downcase(query)

    [book.title, book.subtitle, book.description, book.category, book.goal]
    |> Enum.any?(fn value ->
      is_binary(value) and String.contains?(String.downcase(value), needle)
    end)
  end

  defp node_matches?(_node, ""), do: false

  defp node_matches?(node, needle) do
    [node.title, node.summary, node.curated_text]
    |> Enum.any?(fn value ->
      is_binary(value) and String.contains?(String.downcase(value), needle)
    end)
  end

  defp category_label(%{category: category}) when is_binary(category) do
    case String.trim(category) do
      "" -> "Guides"
      text -> text
    end
  end

  defp category_label(_), do: "Guides"

  defp first_path([]), do: nil
  defp first_path([node | _]), do: node.path

  defp crumbs(nodes, current) do
    nodes
    |> Enum.filter(fn node ->
      current.path == node.path or String.starts_with?(current.path, node.path <> "/")
    end)
    |> Enum.sort_by(&String.length(&1.path))
  end

  defp outline(node, articles) do
    body = public_body(node, articles)

    headings =
      [body.lead, article_text(body.article2), article_text(body.article3)]
      |> Enum.reject(&(&1 in [nil, ""]))
      |> Enum.flat_map(&extract_headings/1)

    extras =
      []
      |> maybe_item(body.article2 && present?(body.article2.example), "Worked example")
      |> maybe_item(body.article3 && present?(body.article3.practice), "Practice")
      |> maybe_item(body.article3 && present?(body.article3.check_question), "Self-check")

    headings ++ extras
  end

  defp extract_headings(text) do
    text
    |> String.split("\n")
    |> Enum.flat_map(fn line ->
      case Regex.run(~r/^\#{1,3}\s+(.+)$/, String.trim(line)) do
        [_, title] -> [%{id: Pathfinder.Slug.from(title, "section"), title: title}]
        _ -> []
      end
    end)
  end

  defp article_text(nil), do: ""
  defp article_text(%{body: body}), do: body || ""

  defp maybe_item(list, true, title),
    do: list ++ [%{id: Pathfinder.Slug.from(title, "section"), title: title}]

  defp maybe_item(list, _, _), do: list

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_), do: false

  defp reading_minutes(node, articles) do
    body = public_body(node, articles)

    words =
      [body.lead, article_text(body.article2), article_text(body.article3)]
      |> Enum.join(" ")
      |> String.split(~r/\s+/, trim: true)
      |> length()

    max(1, div(words + 199, 200))
  end

  defp public_sources(node, article2, article3) do
    (node.sources || [])
    |> Kernel.++(article_sources(article2))
    |> Kernel.++(article_sources(article3))
    |> Enum.uniq()
  end

  defp article_sources(nil), do: []
  defp article_sources(%{sources: sources}) when is_list(sources), do: sources
  defp article_sources(_), do: []

  defp blank(nil), do: nil
  defp blank(""), do: nil
  defp blank(value), do: value
end
