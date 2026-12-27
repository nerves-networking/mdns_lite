# SPDX-FileCopyrightText: 2025 Authors of https://github.com/ash-project/igniter
# SPDX-FileCopyrightText: 2025 Lee Nussbaum
# SPDX-FileCopyrightText: 2026 Frank Hunleth
# SPDX-FileCopyrightText: 2026 Lars Wikman
#
# SPDX-License-Identifier: Apache-2.0
#

defmodule Mix.Tasks.MdnsLite.Install.Docs do
  @moduledoc false

  @spec short_doc() :: String.t()
  def short_doc() do
    "Installs mdns_lite in your Nerves project."
  end

  @spec example() :: String.t()
  def example() do
    "mix igniter.install mdns_lite --hostname my-hostname"
  end

  @spec long_doc() :: String.t()
  def long_doc() do
    """
    #{short_doc()}

    This adds the same `:mdns_lite` configuration that `mix nerves.new` generates:
    the device advertises `<hostname>.local` plus a fixed alias (`nerves.local`
    by default), and the `ssh`, `sftp-ssh` and `epmd` services.

    The configuration is written to `config/target.exs` when that file exists
    (a Nerves project) and to `config/config.exs` otherwise. Keys that are
    already set in `config/config.exs`, `config/target.exs` or
    `config/runtime.exs` are left alone, so it is safe to run more than once.

    ## Example

    ```bash
    #{example()}
    ```

    ## Options

    * `--hostname my-hostname` - An additional hostname to advertise next to
      the device's own hostname. `my-hostname` is advertised as
      "my-hostname.local". Defaults to "nerves" ("nerves.local"). If more than
      one device is on the network, give each a different name or delete the
      alias from the generated `:hosts` list.
    """
  end
end

if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.MdnsLite.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()}"

    @moduledoc __MODULE__.Docs.long_doc()

    use Igniter.Mix.Task
    alias Igniter.Project.Config

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        # Groups allow for overlapping arguments for tasks by the same author
        # See the generators guide for more.
        group: :mdns_lite,
        # *other* dependencies to add
        # i.e `{:foo, "~> 2.0"}`
        adds_deps: [],
        # *other* dependencies to add and call their associated installers, if they exist
        # i.e `{:foo, "~> 2.0"}`
        installs: [],
        # An example invocation
        example: __MODULE__.Docs.example(),
        # A list of environments that this should be installed in.
        only: nil,
        # a list of positional arguments, i.e `[:file]`
        positional: [],
        # Other tasks your task composes using `Igniter.compose_task`, passing in the CLI argv
        # This ensures your option schema includes options from nested tasks
        composes: [],
        # `OptionParser` schema
        schema: [hostname: :string],
        # Default values for the options in the `schema`
        defaults: [],
        # CLI aliases
        aliases: [],
        # A list of options in the schema that are required
        required: []
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      hostname = igniter.args.options[:hostname]

      cond do
        hostname && not (hostname =~ ~r/\A[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\z/) ->
          Igniter.add_issue(
            igniter,
            "Invalid --hostname #{inspect(hostname)}. Expected letters, digits and hyphens."
          )

        Igniter.exists?(igniter, "config/target.exs") ->
          igniter_nerves(igniter, "target.exs")

        true ->
          igniter
          |> igniter_nerves("config.exs")
          |> Igniter.add_notice("""
          The defaults for `mix mdns_lite.install` are intended for Nerves projects.  Please visit
          its README at https://mdns-lite.hexdocs.pm/readme.html for an overview of usage.
          """)
      end
    end

    @spec igniter_nerves(Igniter.t(), String.t()) :: Igniter.t()
    def igniter_nerves(igniter, config_file) do
      igniter
      |> configure_hosts(config_file)
      |> configure_unless_set(config_file, :ttl, 120)
      |> configure_unless_set(
        config_file,
        :services,
        {:code,
         Sourceror.parse_string!("""
           [
             %{protocol: "ssh", port: 22, transport: "tcp"},
             %{protocol: "sftp-ssh", port: 22, transport: "tcp"},
             %{protocol: "epmd", port: 4369, transport: "tcp"}
           ]
         """)}
      )
    end

    # `:hostname` advertises the device's own hostname (nerves-<serial> on the
    # official Nerves systems). The string is a fixed alias for convenience.
    defp configure_hosts(igniter, config_file) do
      hostname = igniter.args.options[:hostname]

      cond do
        configured?(igniter, config_file, :host) ->
          # `:host` is the deprecated name for `:hosts` and takes precedence over
          # it, so adding `:hosts` would have no effect.
          Igniter.add_notice(igniter, """
          mdns_lite: your config sets the deprecated `:host` option, so `:hosts` was not added.
          Rename `host:` to `hosts:` in your `config :mdns_lite` to remove the deprecation warning.
          """)

        hostname && configured?(igniter, config_file, :hosts) ->
          Igniter.add_warning(
            igniter,
            "mdns_lite: `:hosts` is already configured, so --hostname #{hostname} was not applied."
          )

        true ->
          configure_unless_set(igniter, config_file, :hosts, [:hostname, hostname || "nerves"])
      end
    end

    defp configure_unless_set(igniter, config_file, key, value) do
      if configured?(igniter, config_file, key) do
        igniter
      else
        Config.configure_new(igniter, config_file, :mdns_lite, [key], value)
      end
    end

    # target.exs is imported by config.exs, and runtime.exs overrides both, so a
    # value in any of them counts as the user's choice.
    defp configured?(igniter, config_file, key) do
      [config_file, "config.exs", "target.exs", "runtime.exs"]
      |> Enum.uniq()
      |> Enum.any?(&Config.configures_key?(igniter, &1, :mdns_lite, key))
    end
  end
else
  defmodule Mix.Tasks.MdnsLite.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()} | Install `igniter` to use"

    @moduledoc __MODULE__.Docs.long_doc()

    use Mix.Task

    @spec run(list()) :: no_return()
    def run(_argv) do
      Mix.shell().error("""
      The task 'mdns_lite.install' requires igniter. Please install igniter and try again.

      For more information, see: https://igniter.hexdocs.pm/readme.html#installation
      """)

      exit({:shutdown, 1})
    end
  end
end
