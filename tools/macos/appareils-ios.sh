#!/bin/bash

# Lire la sortie JSON de CoreDevice avec le module JSON fourni par Perl sur macOS.
coredevice_json() {
    perl -MJSON::PP -CS -e '
        use strict;
        use warnings;
        use utf8;
        my ($action, $file, $app, $executable) = @ARGV;
        open my $input, "<:raw", $file or die "Impossible de lire la réponse de CoreDevice.\n";
        local $/;
        my $response = decode_json(<$input>);
        my $result = $response->{result};
        die "Réponse de CoreDevice incomplète.\n"
            unless ($response->{info}{outcome} // "") eq "success" && ref($result) eq "HASH";

        if ($action eq "liste") {
            die "Liste des appareils manquante.\n" unless ref($result->{devices}) eq "ARRAY";
            for my $device (@{$result->{devices}}) {
                my $hardware = $device->{hardwareProperties};
                my $connection = $device->{connectionProperties};
                my $id = $device->{identifier} // "";
                next unless ($hardware->{productType} // "") =~ /^iPhone\d+,\d+$/i;
                next if ($hardware->{reality} // $device->{reality} // "physical") ne "physical";
                my $udid = $hardware->{udid} // "";
                next unless $udid =~ /^(?:[0-9a-f]{8}-[0-9a-f]{16}|[0-9a-f]{40})$/i;
                next unless $id =~ /^[a-z0-9][a-z0-9-]*$/i;
                my $name = $device->{deviceProperties}{name} // "";
                $name =~ s/[[:cntrl:]]/ /g;
                $name = "iPhone" if $name eq "";
                my $reachability = "associe";
                if (($connection->{pairingState} // "") ne "paired") {
                    $reachability = "non-associe";
                } elsif (($connection->{tunnelState} // "") eq "unavailable") {
                    $reachability = "absent";
                }
                print "$id\t$reachability\t$name\t" . uc($udid) . "\n";
            }
        } elsif ($action eq "verrou") {
            die "État de verrouillage manquant.\n"
                unless JSON::PP::is_bool($result->{passcodeRequired})
                    && JSON::PP::is_bool($result->{unlockedSinceBoot});
            if (!$result->{unlockedSinceBoot}) {
                print "verrouille-depuis-demarrage\n";
            } else {
                print $result->{passcodeRequired} ? "verrouille\n" : "libre\n";
            }
        } elsif ($action eq "processus") {
            die "Liste des processus manquante.\n" unless ref($result->{runningProcesses}) eq "ARRAY";
            for my $process (@{$result->{runningProcesses}}) {
                my $path = $process->{executable};
                # CoreDevice peut ne fournir que le PID de certains processus système.
                next unless defined($path);
                die "Chemin d’un processus illisible.\n" if ref($path);
                $path =~ s/%([0-9a-fA-F]{2})/chr(hex($1))/eg;
                if ($path =~ m{/\Q$app\E/\Q$executable\E$}) {
                    print "en-cours\n";
                    exit;
                }
            }
            print "arrete\n";
        }
    ' "$@"
}

coredevice_lock_error() {
    # devicectl affiche aussi les causes imbriquées, dont celle du montage de l’image développeur.
    LC_ALL=C grep -Eiq \
        -e '(device|iphone|screen) (is |was )?(still )?(passcode[ -])?locked' \
        -e 'DeviceLocked|PasscodeRequired|0xe80000e2' \
        -e 'unlock (the |your )?(device|iphone)|appareil (est )?(encore )?verrouillé' "$1"
}
