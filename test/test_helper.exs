ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(Pathfinder.Repo, :manual)

# The suite must not call Grok or Ollama. Provider tests inject their own HTTP.
grok = Application.get_env(:pathfinder, Pathfinder.LLM.Grok, [])
Application.put_env(:pathfinder, Pathfinder.LLM.Grok, Keyword.put(grok, :api_key, nil))

ollama = Application.get_env(:pathfinder, Pathfinder.LLM.Ollama, [])
Application.put_env(:pathfinder, Pathfinder.LLM.Ollama, Keyword.put(ollama, :url, nil))
