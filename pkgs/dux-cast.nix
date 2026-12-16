{
  buildGoModule,
  callPackage,
  lib,
  makeWrapper,

  glib,
  gst_all_1,
  libheif,
  pipewire,
  pulseaudio,
}:

let
  source = (callPackage ../_sources/generated.nix { }).dux-cast;
  # dlopen'd through purego, so they never show up as linked libraries
  gstLibs = [
    glib
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
  ];
  gstPlugins = with gst_all_1; [
    gstreamer
    gst-plugins-base
    gst-plugins-good
    gst-plugins-bad # also provides the va elements used for mirroring
    gst-libav
    pipewire
  ];
in
buildGoModule (finalAttrs: {
  inherit (source) pname src;
  version = lib.removePrefix "v" source.version;

  # not managed by nvfetcher: update when the build reports a mismatch after `just update-sources`
  vendorHash = "sha256-JdnJBwV2DHo/1EZ5v6bxC1JK/5PUIZeRmjroMnZrQoQ=";

  env.CGO_ENABLED = 0;
  ldflags = [
    "-s"
    "-w"
  ];

  nativeBuildInputs = [ makeWrapper ];

  postInstall = ''
    wrapProgram $out/bin/cast-helper \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath gstLibs} \
      --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : ${lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0" gstPlugins} \
      --prefix PATH : ${
        lib.makeBinPath [
          gst_all_1.gstreamer # gst-launch-1.0, gst-inspect-1.0 for doubletake
          libheif # heif-dec
          pipewire # pw-metadata
          pulseaudio # pactl for doubletake
        ]
      }
  '';

  meta = {
    description = "Cast the screen, files, music and links from Linux to Chromecast and AirPlay devices";
    longDescription = ''
      Backend of the Dux Shell Cast plugin. Device discovery needs a running avahi-daemon
      (services.avahi.enable on NixOS) and mirroring needs a VA-API driver that can encode H.264 or HEVC.
      AirPlay mirroring additionally needs doubletake on PATH.
    '';
    homepage = "https://github.com/Conava/dux-cast";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "cast-helper";
  };
})
