{ ... }:
{
        flake.modules.darwin.tailscale = {
                homebrew.casks = [ "tailscale-app" ];
        };

        flake.modules.nixos.tailscale = { ... }: {
                services.tailscale = {
                        enable = true;
                        openFirewall = true;
                };
        };
}
