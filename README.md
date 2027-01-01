# Entretien du noyau Mach-O

Ces scripts compilent le noyau Linux avec le support des programmes Mac (Mach-O),
le testent dans une machine virtuelle Debian et le font passer à une nouvelle
version de Linux. Chacun s'arrête à la première erreur et le dit. Il finit par
`OK` ou par `FAIL`.

## L'essentiel

| Je veux… | Commande |
| --- | --- |
| préparer une machine neuve | `./do-setup.sh` |
| tout compiler et tout tester | `./do-all.sh` |
| la même chose pour arm64 | `./do-all-arm64.sh` |
| savoir si un nouveau Linux stable est sorti | `./do-kernel-update.sh --check` |
| passer à ce nouveau Linux | `./do-kernel-update.sh` |
| entrer dans la machine virtuelle | `./do-vm.sh ssh` |
| ouvrir une application de macOS 14 | `./do-macos14-app.sh TextEdit` (voir [plus bas](#ouvrir-une-application-de-macos-14)) |

Rien n'est envoyé sur GitHub par les scripts.

## Où les lancer

Il faut une Debian 13, par exemple celle de WSL. Depuis Windows, dans PowerShell :

```powershell
wsl -d Debian
```

Puis, la première fois :

```sh
mkdir -p ~/Documents/mach-o && cd ~/Documents/mach-o
git clone https://github.com/fredpoint76/mach-o_scripts.git
cd mach-o_scripts
./do-setup.sh
```

`do-setup.sh` installe les paquets Debian nécessaires et télécharge
`mach-o_kernel` et `mach-o_testing` à côté des scripts. Prévoyez 20 Go libres.

Tout reste dans ce dossier commun :

| Dossier | Contenu |
| --- | --- |
| `mach-o_kernel` | sources du noyau |
| `mach-o_testing` | programmes de test |
| `build` | fichiers de compilation, que `./do-clean.sh` efface |
| `kernel_archives` | paquets Debian du noyau |
| `kernel_config` | configurations gardées (facultatif, voir plus bas) |
| `qemu` | disques de la machine virtuelle et sa clé SSH |
| `logs` | résultats des tests et messages des scripts |

## Chaque mois : suivre Linux

1. Regarder s'il y a du nouveau :

   ```sh
   ./do-kernel-update.sh --check
   ```

   ```
   Our sources: 7.4. Last stable version: 7.4.1.
   ```

2. Mettre à jour les sources, puis tout tester :

   ```sh
   ./do-kernel-update.sh
   ./do-all.sh
   ./do-all-arm64.sh
   ```

   Pour une version précise : `./do-kernel-update.sh 7.4.1`.

3. Si tout est `OK`, envoyer sur GitHub :

   ```sh
   git -C ../mach-o_kernel push origin HEAD:main
   ```

   Dans une Debian de WSL, si `git push` demande un identifiant, reliez-le une fois pour
   toutes à la connexion GitHub de Windows. Il faut [GitHub CLI](https://cli.github.com)
   et `gh auth login` dans Windows :

   ```sh
   git config --global credential.https://github.com.helper \
       '!cd /mnt/c && "/mnt/c/Program Files/GitHub CLI/gh.exe" auth git-credential'
   ```

   Sinon, revenir en arrière avant toute autre commande git :

   ```sh
   git -C ../mach-o_kernel reset --hard ORIG_HEAD
   ```

**En cas de conflit**, le script donne la liste des fichiers modifiés à la fois par
Linux et par nous. Dans chacun, git a mis les deux versions entre `<<<<<<<` et
`>>>>>>>` : gardez ce qu'il faut, enlevez ces marques, puis
`git -C ../mach-o_kernel commit -a`. Pour renoncer :
`git -C ../mach-o_kernel merge --abort`. Si git demande qui vous êtes,
donnez-lui `git config --global user.name "Votre nom"` et
`git config --global user.email "votre adresse"` : les deux seront visibles sur GitHub. Une correction (7.4.1 vers 7.4.2) en
donne rarement. Une nouvelle série (7.4 vers 7.5) peut aussi demander d'adapter
notre code.

## Après une modification du code

Pour un changement dans `fs/mach-o` ou `kernel/darwin/mach`, il suffit de refaire
les modules :

```sh
./do-module-compile.sh
./do-module-install.sh
./do-test.sh
```

Pour tout autre changement, il faut un noyau complet : `./do-all.sh`.

## Les scripts un par un

Sans précision, ils travaillent pour amd64. Pour une autre architecture, prenez le
script du même nom qui finit par `-arm64` ou `-i386`. Les programmes Mac i386 se testent
sur amd64 ; un noyau i386 peut seulement être compilé.

| Script | Ce qu'il fait |
| --- | --- |
| `do-setup.sh` | paquets Debian et sources |
| `do-kernel-compile.sh` | noyau et modules, en paquets Debian |
| `do-selftest.sh` | tests du noyau seul dans QEMU, sans disque Debian |
| `do-prep-vm.sh` | disque Debian de la machine virtuelle ; `--new` en refait un neuf |
| `do-kernel-install.sh` | installe le noyau dans la machine virtuelle et la redémarre |
| `do-test.sh` | lance des programmes Mac dans cette Debian et vérifie leur résultat |
| `do-all.sh` | les cinq précédents, dans l'ordre |
| `do-module-compile.sh`, `do-module-install.sh` | seulement les modules |
| `do-kernel-update.sh` | nouvelle version de Linux |
| `do-vm.sh` | `start`, `stop`, `restart`, `status`, `kill`, `ssh [commande]` |
| `do-mount-qcow.sh` | ouvre le disque de la machine virtuelle arrêtée |
| `do-install.sh` | installe le noyau sur une vraie machine Debian, pas dans WSL |
| `do-macos14-disk.sh` | fait le disque de macOS 14 |
| `do-macos14-app.sh` | ouvre une application de macOS 14, `--list`, `--check` |
| `do-clean.sh` | efface les fichiers de compilation |
| `do-commit-kernel.sh` | enregistre les modifications du noyau dans git |
| `do-link-to-arch.sh` | refait les liens `-amd64`, `-arm64`, `-i386` |

Exemples :

```sh
./do-vm.sh ssh uname -r                  # une commande dans la machine virtuelle
./do-mount-qcow.sh tail var/log/dpkg.log # un fichier de son disque, quand elle est arrêtée
JOBS=8 ./do-kernel-compile.sh            # huit processeurs au plus
```

La machine virtuelle est jointe par SSH sur le port 2211 (2212 en arm64) de
`127.0.0.1`. Elle ne change rien au réseau du PC et n'est pas visible des autres machines.

## Ouvrir une application de macOS 14

TextEdit, la Calculette et d'autres applications d'Apple pour arm64 s'ouvrent dans une
fenêtre, avec le noyau arm64. Il faut d'abord ce noyau, puis faire le disque de macOS une
seule fois :

```sh
./do-kernel-compile-arm64.sh
./do-macos14-disk.sh --download
```

La deuxième commande télécharge chez Apple le fichier qui restaure un Mac (14,8 Go) et
contrôle son empreinte. Un téléchargement interrompu reprend où il en était. Si vous avez
déjà ce fichier, donnez son chemin à la place de `--download`. Prévoyez 50 Go libres
pendant le travail ; le disque en garde environ 15. Ces fichiers appartiennent à Apple : ne les
mettez ni sur GitHub, ni dans un dossier partagé.

Ensuite :

```sh
./do-macos14-app.sh --list              # les applications du disque
./do-macos14-app.sh TextEdit            # ouvrir TextEdit
./do-macos14-app.sh --check Calculator  # vérifier sans fenêtre, et garder une image
```

La fenêtre apparaît en une minute environ. Fermez-la pour arrêter. Le disque ne change
jamais : ce que vous y enregistrez est perdu, et une panne ne peut pas l'abîmer.

Après une nouvelle version de Linux, `./do-macos14-app.sh --check` dit si tout marche encore.
Le fonctionnement, les limites et les pannes sont expliqués dans
`mach-o_testing/macos14/README.md`.

## Quand quelque chose ne va pas

| Ce qui arrive | Que faire |
| --- | --- |
| `FAIL` dans `do-all.sh` | lire le fichier de `logs` indiqué dans le message |
| le nouveau noyau ne démarre pas | la machine virtuelle reprend celui de Debian au démarrage suivant. Voir `logs/console-amd64.txt` |
| la machine virtuelle est abîmée | `./do-prep-vm.sh --new`, puis `./do-kernel-install.sh` |
| la machine virtuelle ne répond plus | `./do-vm.sh kill` |
| des erreurs étranges après une coupure de courant | `./do-clean.sh`, puis `./do-all.sh` |
| `E_FAIL` au lancement de WSL | le disque Windows qui contient Debian est plein |
| `gcc-multilib is installed` dans `do-setup.sh` | pour l'arm64 seulement : `sudo apt-get remove gcc-multilib`, puis `./do-setup.sh`. Debian refuse ce paquet à côté du compilateur arm64, et `gcc-14-multilib`, que le script installe, suffit pour le reste |
| `/dev/kvm can not be used` | ajoutez-vous au groupe : `sudo adduser $USER kvm`, puis rouvrez Debian |
| `has no window` dans `do-macos14-app.sh` | lire la fin de `logs/console-macos14.txt`. Certaines applications ne marchent pas encore (liste dans `mach-o_testing/macos14/README.md`) ; TextEdit doit marcher |
| `No screen here` | la commande est lancée sans écran, par SSH par exemple : utilisez `--check`, ou ouvrez Debian depuis Windows |
| `/dev/nbd0 is in use` | `NBD=/dev/nbd1 ./do-mount-qcow.sh` |

## Changer les options du noyau

Sans fichier dans `kernel_config`, les scripts partent des options par défaut de Linux et
ajoutent celles de Mach-O. Pour garder les vôtres, enregistrez-les sous le nom
`kernel_config/config.amd64.7.4.0`, avec l'architecture et la version :

```sh
make -C ../mach-o_kernel O=$PWD/../build/amd64.7.4.0 menuconfig
mkdir -p ../kernel_config
cp ../build/amd64.7.4.0/.config ../kernel_config/config.amd64.7.4.0
```
