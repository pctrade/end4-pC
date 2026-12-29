pragma Singleton
pragma ComponentBehavior: Bound

// From https://git.outfoxxed.me/outfoxxed/nixnew
// It does not have a license, but the author is okay with redistribution.

import QtQml.Models
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.modules.common

/**
 * A service that provides easy access to the active Mpris player.
 */
Singleton {
	id: root;
	property list<MprisPlayer> players: Mpris.players.values.filter(player => isRealPlayer(player));
	// Off by default: KDE Connect phone sessions must not steal PC media keys.
	property bool allowPhonePlayers: false;
	property MprisPlayer trackedPlayer: null;

	readonly property string preferredPlayerName: Config.options.bar.media.preferredPlayer.trim().toLowerCase();
	readonly property var preferredPlayerNames: preferredPlayerName.split(",").map(name => name.trim()).filter(name => name.length > 0);
	readonly property MprisPlayer preferredPlayer: {
		for (const name of preferredPlayerNames) {
			for (const p of root.players) {
				if ((p.identity ?? "").toLowerCase().includes(name) ||
					(p.desktopEntry ?? "").toLowerCase().includes(name))
					return p;
			}
		}
		return null;
	}

	property MprisPlayer manualPlayer: null;
	property MprisPlayer activePlayer: manualPlayer ?? preferredPlayer ?? trackedPlayer ?? root.players[0] ?? null;
	signal trackChanged(reverse: bool);

	property bool __reverse: false;

	property var activeTrack;

	readonly property bool hasActivePlasmaIntegration: Mpris.players.values.some(
		p => p.dbusName?.startsWith('org.mpris.MediaPlayer2.plasma-browser-integration')
	)
	function isPhonePlayer(player) {
		const bus = (player?.dbusName ?? "").toLowerCase();
		const identity = (player?.identity ?? "").toLowerCase();
		const desktopEntry = (player?.desktopEntry ?? "").toLowerCase();
		return bus.includes("kdeconnect") || identity.includes("kde connect") || desktopEntry.includes("kdeconnect");
	}
	function isRealPlayer(player) {
		// KDE Connect mirrors the phone's media session over MPRIS. It is not a
		// PC player and must not steal media keys/controls from the PC unless
		// phone players are explicitly allowed.
		if (!root.allowPhonePlayers && isPhonePlayer(player)) {
			return false;
		}
        if (!Config.options.media.filterDuplicatePlayers) {
            return true;
        }
        return (
            // Remove native browser buses only if plasma-browser-integration is actually active on D-Bus
            !(hasActivePlasmaIntegration && player.dbusName.startsWith('org.mpris.MediaPlayer2.firefox')) && !(hasActivePlasmaIntegration && player.dbusName.startsWith('org.mpris.MediaPlayer2.chromium')) &&
            // playerctld just copies other buses and we don't need duplicates
            !player.dbusName?.startsWith('org.mpris.MediaPlayer2.playerctld') &&
            // Non-instance mpd bus
            !(player.dbusName?.endsWith('.mpd') && !player.dbusName.endsWith('MediaPlayer2.mpd')));
    }

	// Original stuff from fox below
	Instantiator {
		model: root.players;

		Connections {
			required property MprisPlayer modelData;
			target: modelData;

			Component.onCompleted: {
				if (root.trackedPlayer == null || modelData.isPlaying) {
					root.trackedPlayer = modelData;
				}
			}

			Component.onDestruction: {
				if (root.trackedPlayer === modelData || root.trackedPlayer == null || !root.trackedPlayer?.isPlaying) {
					let nextPlayer = null;
					for (const player of root.players) {
						if (player.isPlaying) { nextPlayer = player; break; }
					}
					root.trackedPlayer = nextPlayer ?? root.players[0] ?? null;
				}
			}

			function onPlaybackStateChanged() {
				if (modelData.isPlaying) root.trackedPlayer = modelData;
			}
		}
	}

	Connections {
		target: activePlayer

		function onPostTrackChanged() {
			root.updateTrack();
		}

		function onTrackArtUrlChanged() {
			if (root.activePlayer?.uniqueId == root.activeTrack?.uniqueId && root.activePlayer?.trackArtUrl != root.activeTrack?.artUrl) {
				// cantata likes to send cover updates *BEFORE* updating the track info.
				// as such, art url changes shouldn't be able to break the reverse animation
				const r = root.__reverse;
				root.updateTrack();
				root.__reverse = r;
			}
		}
	}

	onActivePlayerChanged: this.updateTrack();

	function updateTrack() {
		//console.log(`update: ${this.activePlayer?.trackTitle ?? ""} : ${this.activePlayer?.trackArtists}`)
		this.activeTrack = {
			uniqueId: this.activePlayer?.uniqueId ?? 0,
			artUrl: this.activePlayer?.trackArtUrl ?? "",
			title: this.activePlayer?.trackTitle || Translation.tr("Unknown Title"),
			artist: this.activePlayer?.trackArtist || Translation.tr("Unknown Artist"),
			album: this.activePlayer?.trackAlbum || Translation.tr("Unknown Album"),
		};

		this.trackChanged(__reverse);
		this.__reverse = false;
	}

	property bool isPlaying: this.activePlayer && this.activePlayer.isPlaying;
	property bool canTogglePlaying: this.activePlayer?.canTogglePlaying ?? false;
	function togglePlaying() {
		if (this.canTogglePlaying) this.activePlayer.togglePlaying();
	}

	property bool canGoPrevious: this.activePlayer?.canGoPrevious ?? false;
	function previous() {
		if (this.canGoPrevious) {
			this.__reverse = true;
			this.activePlayer.previous();
		}
	}

	property bool canGoNext: this.activePlayer?.canGoNext ?? false;
	function next() {
		if (this.canGoNext) {
			this.__reverse = false;
			this.activePlayer.next();
		}
	}

	property bool canChangeVolume: this.activePlayer && this.activePlayer.volumeSupported && this.activePlayer.canControl;

	property bool loopSupported: this.activePlayer && this.activePlayer.loopSupported && this.activePlayer.canControl;
	property var loopState: this.activePlayer?.loopState ?? MprisLoopState.None;
	function setLoopState(loopState: var) {
		if (this.loopSupported) {
			this.activePlayer.loopState = loopState;
		}
	}

	property bool shuffleSupported: this.activePlayer && this.activePlayer.shuffleSupported && this.activePlayer.canControl;
	property bool hasShuffle: this.activePlayer?.shuffle ?? false;
	function setShuffle(shuffle: bool) {
		if (this.shuffleSupported) {
			this.activePlayer.shuffle = shuffle;
		}
	}

	function setActivePlayer(player: MprisPlayer) {
		const targetPlayer = player ?? root.players[0];
		console.log(`[Mpris] Active player ${targetPlayer} << ${activePlayer}`)

		if (targetPlayer && this.activePlayer) {
			this.__reverse = root.players.indexOf(targetPlayer) < root.players.indexOf(this.activePlayer);
		} else {
			// always animate forward if going to null
			this.__reverse = false;
		}

		this.trackedPlayer = targetPlayer;
	}

	function togglePhonePlayers() {
		root.allowPhonePlayers = !root.allowPhonePlayers;
		if (!root.allowPhonePlayers && root.isPhonePlayer(root.manualPlayer)) {
			root.manualPlayer = null;
		}
	}

	IpcHandler {
		target: "mpris"

		function togglePhonePlayers(): void { root.togglePhonePlayers(); }

		function pauseAll(): void {
			for (const player of root.players) {
				if (player.canPause) player.pause();
			}
		}

		function playPause(): void { root.togglePlaying(); }
		function previous(): void { root.previous(); }
		function next(): void { root.next(); }
	}
}