# Mobile Plymouth Splash #############################################################################################################################

{
    config,
    lib,
    pkgs,
    inputs,
    ...
}:
let
    logoWidth = 440;
    progressBarWidth = 440;
    screenHeight = 1440;
    logoAlignment = 0.42;
    progressBarAlignment = 0.62;
    progressBarHeight = 6;
    titleHeight = 21;

    mobileTheme =
        pkgs.runCommand "plymouth-theme-nixos-mobile"
            {
                nativeBuildInputs = [ pkgs.imagemagick ];
            }
            ''
                theme=$out/share/plymouth/themes/nixos-mobile
                mkdir -p $theme

                cp ${inputs.nixos-plymouth}/src/resources/*.png $theme/
                chmod +w $theme/*.png
                magick mogrify -resize ${toString logoWidth}x -strip $theme/throbber-*.png

                logoHeight=$(magick identify -format '%h' $theme/throbber-0001.png)
                inkBottom=$logoHeight
                for frame in $theme/throbber-*.png; do
                    box=$(magick identify -format '%@' "$frame")
                    height=''${box#*x}
                    height=''${height%%+*}
                    offset=''${box##*+}
                    [ $((height + offset)) -lt $inkBottom ] && inkBottom=$((height + offset))
                done
                logoBottom=$(awk "BEGIN { print ${toString logoAlignment} * ${toString screenHeight} - $logoHeight / 2 + $inkBottom }")
                barTop=$(awk "BEGIN { print ${toString progressBarAlignment} * (${toString screenHeight} - ${toString progressBarHeight}) }")
                titleAlignment=$(awk "BEGIN { printf \"%.4f\", (($logoBottom + $barTop - ${toString titleHeight}) / 2) / (${toString screenHeight} - ${toString titleHeight}) }")

                n=0
                for frame in $theme/throbber-*.png; do
                    for _ in 1 2; do
                        n=$((n + 1))
                        cp "$frame" "$theme/frame-$(printf '%04d' "$n").png"
                    done
                    rm "$frame"
                done
                for frame in $theme/frame-*.png; do
                    mv "$frame" "$theme/throbber-''${frame##*frame-}"
                done

                cat > $theme/nixos-mobile.plymouth <<EOF
                [Plymouth Theme]
                Name=nixos-mobile
                Description=NixOS logo and progress bar, laid out for a 720x1440 panel in either orientation
                ModuleName=two-step

                [two-step]
                ImageDir=$theme
                Font=DejaVu Sans 14

                BackgroundStartColor=0x000000
                BackgroundEndColor=0x000000

                HorizontalAlignment=.5
                VerticalAlignment=${toString logoAlignment}
                Transition=fade-over
                TransitionDuration=6.0
                MessageBelowAnimation=true

                TitleFont=DejaVu Sans 16
                TitleHorizontalAlignment=.5
                TitleVerticalAlignment=$titleAlignment

                ProgressBarWidth=${toString progressBarWidth}
                ProgressBarHeight=${toString progressBarHeight}
                ProgressBarHorizontalAlignment=.5
                ProgressBarVerticalAlignment=${toString progressBarAlignment}
                ProgressBarBackgroundColor=0x606060
                ProgressBarForegroundColor=0xffffff

                DialogHorizontalAlignment=.5
                DialogVerticalAlignment=.5
                DialogClearsFirmwareBackground=false

                [boot-up]
                Title=Starting Up...
                UseAnimation=true
                UseEndAnimation=false
                UseFirmwareBackground=false
                SuppressMessages=false
                ProgressBarShowPercentComplete=false
                UseProgressBar=true

                [shutdown]
                Title=Shutting Down...
                UseAnimation=true
                UseEndAnimation=false
                UseFirmwareBackground=false
                SuppressMessages=false
                ProgressBarShowPercentComplete=false
                UseProgressBar=true

                [reboot]
                Title=Restarting...
                UseAnimation=true
                UseEndAnimation=false
                UseFirmwareBackground=false
                SuppressMessages=false
                ProgressBarShowPercentComplete=false
                UseProgressBar=true
                EOF
            '';
in
{
    config = lib.mkIf config.technet.phone.enable {
        boot = {
            kernelParams = [
                "plymouth.ignore-serial-consoles"
                "plymouth.force-scale=1"
            ];

            plymouth = {
                theme = lib.mkForce "nixos-mobile";
                themePackages = [ mobileTheme ];
                # Volume up stands in for Esc, which toggles the splash and the boot log; plymouth takes only one such key, so volume down is unbound.
                extraConfig = "XkbExtraEscButton=0x1008ff13";
            };

            initrd.systemd = {
                paths."systemd-ask-password-plymouth".enable = false;
                services."systemd-ask-password-plymouth".enable = false;
            };
        };

        systemd.services.phosh.after = [ "plymouth-quit-wait.service" ];
        systemd.services.x-de.after = [ "plymouth-quit-wait.service" ];
    };
}
