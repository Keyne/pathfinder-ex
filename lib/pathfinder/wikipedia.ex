defmodule Pathfinder.Wikipedia do
  @moduledoc """
  Resolves English Wikipedia article titles.

  A title is kept only when the summary API returns a real article.
  Disambiguation pages are dropped. The caller supplies the HTTP
  function, so tests never reach the network. A slow call stops at
  the timeout and is skipped. Lookups do not retry.

  One Go deeper answer asks for at most four titles per child and at
  most five children. `max_lookups` (default 20) caps the HTTP calls
  for that answer. `timeout_ms` (default 1200) caps each request.
  """

  @default_timeout 1_200
  @default_max_lookups 20
  @max_titles 4
  @title_max 120
  @extract_max 180
  @user_agent "Pathfinder/1.0 (local learning planner)"

  @type link :: %{
          title: String.t(),
          url: String.t(),
          extract: String.t() | nil,
          thumbnail: String.t() | nil
        }

  @spec search_link(String.t()) :: link()
  def search_link(name) when is_binary(name) do
    query = URI.encode_www_form(String.trim(name))

    %{
      title: "Search Wikipedia for #{String.trim(name)}",
      url: "https://en.wikipedia.org/wiki/Special:Search?search=#{query}",
      extract: nil,
      thumbnail: nil
    }
  end

  @spec timeout_ms() :: pos_integer()
  def timeout_ms, do: setting(:timeout_ms, @default_timeout)

  @spec max_lookups() :: pos_integer()
  def max_lookups, do: setting(:max_lookups, @default_max_lookups)

  @spec max_titles() :: 4
  def max_titles, do: @max_titles

  @doc """
  Resolves titles in order. Missing, disambiguating, and timed-out
  titles are omitted. The page is not blocked: each call has a short
  timeout and a failure becomes an empty slot.
  """
  @spec resolve_titles([String.t()], keyword()) :: [link()]
  def resolve_titles(titles, opts \\ []) when is_list(titles) do
    {links, _left} = resolve_budget(titles, max_lookups(), opts)
    links
  end

  @doc """
  Resolves Wikipedia titles for every child of one Go deeper answer.

  Lookups share one budget. When the budget is gone, later titles are
  skipped and a child with no resolved article gets a search link.
  """
  @spec attach_links([map()], keyword()) :: [map()]
  def attach_links(children, opts \\ []) when is_list(children) do
    budget = Keyword.get(opts, :max_lookups, max_lookups())

    {linked, _left} =
      Enum.map_reduce(children, budget, fn child, left ->
        titles = child[:wikipedia] || child["wikipedia"] || []
        {resolved, left} = resolve_budget(titles, left, opts)
        links = if resolved == [], do: [search_link(child_name(child))], else: resolved
        {Map.put(child, :links, links), left}
      end)

    linked
  end

  @spec get(String.t()) :: {:ok, %{status: integer(), body: term()}} | {:error, term()}
  def get(url) when is_binary(url) do
    case Req.get(url,
           headers: [{"user-agent", @user_agent}, {"accept", "application/json"}],
           receive_timeout: timeout_ms(),
           retry: false
         ) do
      {:ok, %Req.Response{status: status, body: body}} ->
        {:ok, %{status: status, body: body}}

      {:error, exception} ->
        {:error, {:request, Exception.message(exception)}}
    end
  end

  @spec offline(String.t()) :: {:error, :offline}
  def offline(_url), do: {:error, :offline}

  defp http_fun do
    Application.get_env(:pathfinder, :wikipedia_http, &get/1)
  end

  defp resolve_budget(titles, budget, opts) when is_integer(budget) and budget >= 0 do
    http = Keyword.get(opts, :http) || http_fun()
    cleaned = titles |> clean_titles() |> Enum.take(budget)

    links =
      cleaned
      |> Enum.flat_map(&fetch_title(http, &1))
      |> uniq_urls()

    {links, budget - length(cleaned)}
  end

  defp child_name(%{name: name}) when is_binary(name), do: name
  defp child_name(%{"name" => name}) when is_binary(name), do: name
  defp child_name(_child), do: "this step"

  defp setting(key, default) do
    :pathfinder
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(key, default)
  end

  defp clean_titles(titles) do
    titles
    |> Enum.flat_map(&clean_title/1)
    |> uniq_titles()
    |> Enum.take(@max_titles)
  end

  defp clean_title(title) when is_binary(title) do
    case title |> String.trim() |> String.slice(0, @title_max) do
      "" -> []
      text -> [text]
    end
  end

  defp clean_title(_title), do: []

  defp uniq_titles(titles) do
    {kept, _seen} =
      Enum.reduce(titles, {[], MapSet.new()}, fn title, {kept, seen} ->
        key = String.downcase(title)

        if MapSet.member?(seen, key) do
          {kept, seen}
        else
          {kept ++ [title], MapSet.put(seen, key)}
        end
      end)

    kept
  end

  defp fetch_title(http, title) do
    url = summary_url(title)

    case timed_http(http, url) do
      {:ok, %{status: 200, body: body}} -> take_article(body)
      _other -> []
    end
  end

  defp timed_http(http, url) do
    timeout = timeout_ms()
    task = Task.async(fn -> http.(url) end)

    case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      {:exit, _reason} -> {:error, :timeout}
      nil -> {:error, :timeout}
    end
  end

  defp summary_url(title) do
    encoded = URI.encode(String.replace(title, " ", "_"), &URI.char_unreserved?/1)
    "https://en.wikipedia.org/api/rest_v1/page/summary/" <> encoded
  end

  defp take_article(%{"type" => "disambiguation"}), do: []

  defp take_article(%{"title" => title, "content_urls" => urls} = body) when is_binary(title) do
    case page_url(urls) do
      nil -> []
      url -> [article(title, url, body["extract"], thumbnail(body))]
    end
  end

  defp take_article(_body), do: []

  defp article(title, url, extract, thumbnail) do
    %{
      title: title,
      url: url,
      extract: clip_extract(extract),
      thumbnail: thumbnail
    }
  end

  defp page_url(%{"desktop" => %{"page" => url}}) when is_binary(url) do
    if String.starts_with?(url, "https://en.wikipedia.org/wiki/"), do: url
  end

  defp page_url(_urls), do: nil

  defp thumbnail(%{"thumbnail" => %{"source" => source}}) when is_binary(source) do
    if String.starts_with?(source, "https://upload.wikimedia.org/"), do: source
  end

  defp thumbnail(_body), do: nil

  defp clip_extract(text) when is_binary(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> String.slice(trimmed, 0, @extract_max)
    end
  end

  defp clip_extract(_text), do: nil

  defp uniq_urls(links) do
    {kept, _seen} =
      Enum.reduce(links, {[], MapSet.new()}, fn link, {kept, seen} ->
        if MapSet.member?(seen, link.url) do
          {kept, seen}
        else
          {kept ++ [link], MapSet.put(seen, link.url)}
        end
      end)

    kept
  end
end
