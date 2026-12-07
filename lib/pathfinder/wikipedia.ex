defmodule Pathfinder.Wikipedia do
  @moduledoc """
  Resolves English Wikipedia article titles.

  A title is kept only when the summary API returns a real article.
  Disambiguation pages are dropped. The caller supplies the HTTP
  function, so tests never reach the network. A slow call stops at
  the timeout and is skipped.
  """

  @timeout 1_200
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

  @doc """
  Resolves titles in order. Missing, disambiguating, and timed-out
  titles are omitted. The page is not blocked: each call has a short
  timeout and a failure becomes an empty slot.
  """
  @spec resolve_titles([String.t()], keyword()) :: [link()]
  def resolve_titles(titles, opts \\ []) when is_list(titles) do
    http = Keyword.get(opts, :http) || http_fun()

    titles
    |> clean_titles()
    |> Enum.flat_map(&fetch_title(http, &1))
    |> uniq_urls()
  end

  @spec get(String.t()) :: {:ok, %{status: integer(), body: term()}} | {:error, term()}
  def get(url) when is_binary(url) do
    case Req.get(url,
           headers: [{"user-agent", @user_agent}, {"accept", "application/json"}],
           receive_timeout: @timeout,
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

  defp clean_titles(titles) do
    titles
    |> Enum.flat_map(&clean_title/1)
    |> uniq_titles()
    |> Enum.take(4)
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

    case http.(url) do
      {:ok, %{status: 200, body: body}} -> take_article(body)
      _other -> []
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
