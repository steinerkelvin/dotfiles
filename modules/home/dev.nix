{ inputs, config, ... }:

{
  flake.homeConfigurations.dev =
    inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = import inputs.nixpkgs {
        system = "x86_64-linux";
        config.allowUnfree = true;
        # The remote module installs tmate, which nixpkgs marks insecure
        # (unmaintained upstream, CVE-2018-19387). Version-pinned, so a tmate
        # bump fails evaluation again and forces a re-look.
        config.permittedInsecurePackages = [ "tmate-unstable-2022-08-07" ];
      };
      modules = [
        config.flake.homeModules.base-dev
        config.flake.homeModules.ai-skills
        config.flake.homeModules.claude-hooks
        (_: {
          home = {
            username = "dev";
            homeDirectory = "/home/dev";
            stateVersion = "25.05";
          };
          programs.claude-code.enable = true;
          programs.ai-skills = {
            enableStructuralSearch = true;
            enableCodeStats = true;
            enableDiagramTools = true;
          };
          programs.claude-hooks.enableCwdDirenv = true;
        })
      ];
    };
}
