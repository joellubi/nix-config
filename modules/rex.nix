{ inputs, ... }:
{
        flake.modules.nixos.rex =
                { config, lib, ... }:
                let
                        cfg = config.services.personalRex;
                in
                {
                        options.services.personalRex = {
                                enable = lib.mkEnableOption "a personal Rex server";
                                userName = lib.mkOption {
                                        type = lib.types.str;
                                        description = "User whose Home Manager configuration runs the Rex server.";
                                };
                        };

                        config = lib.mkIf cfg.enable {
                                services.openssh.settings.Macs = [
                                        "hmac-sha2-512-etm@openssh.com"
                                        "hmac-sha2-256-etm@openssh.com"
                                        "umac-128-etm@openssh.com"
                                        "hmac-sha2-256"
                                ];

                                users.users.${cfg.userName}.linger = true;
                                home-manager.users.${cfg.userName} = {
                                        imports = [ inputs.rex.homeManagerModules.default ];
                                        programs.rex.enable = true;
                                        services.rex.enable = true;
                                        programs.ssh.enable = true;
                                };
                        };
                };
}
