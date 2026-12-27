# SPDX-FileCopyrightText: 2026 Lars Wikman
#
# SPDX-License-Identifier: Apache-2.0
#
defmodule Mix.Tasks.VintageNetDirect.Install.Docs do
  @moduledoc false

  @spec short_doc() :: String.t()
  def short_doc() do
    "Installs vintage_net_direct in your Nerves project."
  end

  @spec example() :: String.t()
  def example() do
    "mix igniter.install vintage_net_direct"
  end

  @spec long_doc() :: String.t()
  def long_doc() do
    """
    #{short_doc()}

    This adds a USB gadget network interface to VintageNet's configuration in
    `config/target.exs`:

    ```elixir
    config :vintage_net,
      config: [
        {"usb0", %{type: VintageNetDirect}}
      ]
    ```

    VintageNet's base configuration is added if the project doesn't have it.
    Other network interfaces are kept and if the interface is already
    configured, it's left as it is.

    If the project doesn't have a `config/target.exs`, the configuration is
    written to `config/config.exs`.

    ## Example

    ```bash
    #{example()}
    ```

    ## Options

    * `--direct-ifname` - The name of the network interface to configure.
      Defaults to `usb0`, the first USB gadget Ethernet interface.
    """
  end
end

if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.VintageNetDirect.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()}"

    @moduledoc __MODULE__.Docs.long_doc()

    use Igniter.Mix.Task

    alias VintageNet.Generator

    # Released versions of vintage_net don't have VintageNet.Generator yet
    @compile {:no_warn_undefined, Generator}

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :vintage_net_direct,
        example: __MODULE__.Docs.example(),
        schema: [direct_ifname: :string],
        defaults: [direct_ifname: "usb0"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      ifname = igniter.args.options[:direct_ifname]

      cond do
        not Code.ensure_loaded?(Generator) ->
          Igniter.add_issue(
            igniter,
            "vintage_net_direct: update vintage_net to a version that has VintageNet.Generator"
          )

        ifname =~ ~r/\A[A-Za-z0-9_.-]{1,15}\z/ ->
          path = "config/#{Generator.config_file(igniter)}"
          before = content(igniter, path)
          igniter = Generator.add_interface(igniter, ifname, %{type: VintageNetDirect})

          if content(igniter, path) == before do
            igniter
          else
            Igniter.add_notice(igniter, """
            vintage_net_direct: #{inspect(ifname)} was added to #{path}. It needs a
            device with a USB gadget port.
            """)
          end

        true ->
          Igniter.add_issue(
            igniter,
            "vintage_net_direct: invalid --direct-ifname #{inspect(ifname)}. Pass a name like usb0."
          )
      end
    end

    defp content(igniter, path) do
      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} -> Rewrite.Source.get(source, :content)
        _ -> nil
      end
    end
  end
else
  defmodule Mix.Tasks.VintageNetDirect.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()} | Install `igniter` to use"

    @moduledoc __MODULE__.Docs.long_doc()

    use Mix.Task

    @impl Mix.Task
    def run(_argv) do
      Mix.shell().error("""
      The task 'vintage_net_direct.install' requires igniter. Please install igniter and try again.

      For more information, see: https://igniter.hexdocs.pm/readme.html#installation
      """)

      exit({:shutdown, 1})
    end
  end
end
