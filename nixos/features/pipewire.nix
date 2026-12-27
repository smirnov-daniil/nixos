{
  flake.modules.nixos.pipewire = {
    config,
    lib,
    ...
  }: let
    cfg = config.services.pipewire;
  in {
    imports = [./_desktop.nix];
    config = lib.mkIf (config.desktop.enable && cfg.enable) {
      security.rtkit.enable = lib.mkDefault true;
      environment.systemPackages = lib.optional (!config.services.jack.jackd.enable) cfg.package.jack;
      services.pipewire = {
        # Without at least one of these, services.pipewire.audio.enable defaults
        # to false and PipeWire runs compositor-only: no ALSA devices, no
        # sources, just a Dummy Output.
        alsa.support32Bit = lib.mkDefault cfg.alsa.enable;

        # extraConfig = {
        #   # cooler denoising
        #   pipewire."99-input-denoising" = {
        #     "context.modules" = [
        #       {
        #         "name" = "libpipewire-module-filter-chain";
        #         "args" = {
        #           "node.description" = "DeepFilter Noise Cancelling Source";
        #           "media.name" = "DeepFilter Noise Cancelling Source";
        #           "filter.graph" = {
        #             "nodes" = [
        #               {
        #                 "type" = "ladspa";
        #                 "name" = "DeepFilter Mono";
        #                 "plugin" = "${pkgs.deepfilternet}/lib/ladspa/libdeep_filter_ladspa.so";
        #                 "label" = "deep_filter_mono";
        #                 # "control" = {
        #                 #   "Attenuation Limit (dB)" = cfg.source.attenuation;
        #                 # };
        #               }
        #             ];
        #           };
        #           "audio.rate" = 48000;
        #           "capture.props" = {
        #             "node.name" = "deep_filter_mono_input";
        #             "node.passive" = true;
        #           };
        #           "playback.props" = {
        #             "node.name" = "deep_filter_mono_output";
        #             "media.class" = "Audio/Source";
        #           };
        #         };
        #       }
        #     ];
        #   };

        # https://discourse.nixos.org/t/pipewire-rnnoise-module-wont-work/58975/12
        # pipewire."99-input-denoising" = {
        #   "context.modules" = [
        #     {
        #       name = "libpipewire-module-filter-chain";
        #       args = {
        #         "node.description" = "Noise Canceling source";
        #         "media.name" = "Noise Canceling source";
        #         "filter.graph" = {
        #           nodes = [
        #             {
        #               type = "ladspa";
        #               name = "rnnoise";
        #               plugin = "${pkgs.rnnoise-plugin}/lib/ladspa/librnnoise_ladspa.so";
        #               label = "noise_suppressor_mono";
        #               control = {
        #                 "VAD Threshold (%)" = 50.0;
        #                 "VAD Grace Period (ms)" = 200;
        #                 "Retroactive VAD Grace (ms)" = 0;
        #               };
        #             }
        #           ];
        #         };
        #         "capture.props" = {
        #           "node.name" = "capture.rnnoise_source";
        #           "node.passive" = true;
        #           "audio.rate" = 48000;
        #         };
        #         "playback.props" = {
        #           "node.name" = "rnnoise_source";
        #           "media.class" = "Audio/Source";
        #           "audio.rate" = 48000;
        #         };
        #       };
        #     }
        #   ];
        # };
        # };
      };
    };
  };
}
