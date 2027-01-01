import { useEffect, useState } from "react";
import { authApi, type AuthUser } from "./services/authApi";
import {
  gameApi,
  type GameSession,
  type Lobby,
  type EngineState,
} from "./services/gameApi";
import "./App.css";
import { useGameSounds, playSound, toggleMuted, isMuted } from "./sounds";
import Board from "./features/board/components/Board";
import PlayerToken from "./features/board/components/PlayerToken";
import { TokenContext, assignTokens } from "./features/board/components/tokens";
import GameControls from "./features/game/components/GameControls";
import TokenPicker from "./features/game/components/TokenPicker";

export default function App() {
  const [mode, setMode] = useState<"login" | "register">("login");
  const [user, setUser] = useState<AuthUser | null>(null);

  const [email, setEmail] = useState("");
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [confirmation, setConfirmation] = useState("");

  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);
  const [checkingSession, setCheckingSession] = useState(true);

  const [screen, setScreen] = useState<"home" | "join" | "lobby" | "board">("home");
  const [gameState, setGameState] = useState<EngineState | null>(null);
  const [games, setGames] = useState<GameSession[]>([]);
  const [lobby, setLobby] = useState<Lobby | null>(null);
  const [muted, setMuted] = useState(isMuted);
  useGameSounds(screen === "board" ? gameState : null);

  async function restoreGame(isCancelled: () => boolean = () => false) {
    try {
      const activeGames = await gameApi.mine();
      const activeGame = activeGames.find(
        (game) => game.status === "waiting" || game.status === "playing"
      );
      if (!activeGame) return;

      const restoredLobby = await gameApi.show(activeGame.id);
      if (isCancelled()) return;
      setLobby(restoredLobby);

      if (activeGame.status === "waiting") {
        setScreen("lobby");
        return;
      }

      const result = await gameApi.state(activeGame.id);
      if (isCancelled()) return;
      setGameState(result.state);
      setScreen("board");
    } catch (err) {
      if (!isCancelled()) {
        setError(err instanceof Error ? err.message : "Could not restore game.");
      }
    }
  }

  useEffect(() => {
    let cancelled = false;

    async function restoreSession() {
      try {
        const result = await authApi.me();

        if (cancelled) return;

        setUser(result.user);

        await restoreGame(() => cancelled);
      } catch {
      } finally {
        if (!cancelled) {
          setCheckingSession(false);
        }
      }
    }

    restoreSession();

    return () => {
      cancelled = true;
    };
  }, []);

  
  useEffect(() => {
    if (screen !== "lobby" || !lobby) return;

    let cancelled = false;
    let checking = false;

    async function checkLobby() {
      if (checking) return;
      checking = true;

      try {
        const updatedLobby = await gameApi.show(lobby!.id);
        if (cancelled) return;

        setLobby(updatedLobby);

        if (updatedLobby.status === "playing") {
          const result = await gameApi.state(lobby!.id);

          if (!cancelled) {
            setGameState(result.state);
            setScreen("board");
          }
        }
      } catch {
      } finally {
        checking = false;
      }
    }

    checkLobby();
    const interval = window.setInterval(checkLobby, 2000);

    return () => {
      cancelled = true;
      window.clearInterval(interval);
    };
  }, [screen, lobby?.id]);

  useEffect(() => {
    if (screen !== "board" || !lobby) return;

    let cancelled = false;
    let refreshing = false;

    async function refreshGameState() {
      if (refreshing) return;
      refreshing = true;

      try {
        const result = await gameApi.state(lobby!.id);

        if (!cancelled) {
          setGameState(result.state);
        }
      } catch {
      } finally {
        refreshing = false;
      }
    }

    const interval = window.setInterval(refreshGameState, 2000);

    return () => {
      cancelled = true;
      window.clearInterval(interval);
    };
  }, [screen, lobby?.id]);

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError("");
    setLoading(true);

    try {
      if (mode === "register") {
        await authApi.register({
          email,
          username,
          password,
          password_confirmation: confirmation,
        });
      }

      const result = await authApi.login(email, password);
      setUser(result.user);
      await restoreGame();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Request failed.");
    } finally {
      setLoading(false);
    }
  }

  async function handleLogout() {
    try {
      await authApi.logout();
      setUser(null);
      setLobby(null);
      setGameState(null);
      setScreen("home");
      setPassword("");
      setError("");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Logout failed.");
    }
  }

  async function handleCreateGame() {
    setError("");
    setLoading(true);

    try {
      const result = await gameApi.create();
      const createdLobby = await gameApi.show(result.gameId);

      setLobby(createdLobby);
      setScreen("lobby");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not create game.");
    } finally {
      setLoading(false);
    }
  }

  async function handleOpenJoin() {
    setError("");
    setLoading(true);

    try {
      const result = await gameApi.list();
      setGames(result);
      setScreen("join");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not load games.");
    } finally {
      setLoading(false);
    }
  }

  async function handleJoinGame(gameId: number) {
    setError("");
    setLoading(true);

    try {
      await gameApi.join(gameId);

      const joinedLobby = await gameApi.show(gameId);
      setLobby(joinedLobby);
      setScreen("lobby");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not join game.");
    } finally {
      setLoading(false);
    }
  }

  async function refreshLobby() {
    if (!lobby) return;

    setError("");
    setLoading(true);

    try {
      const updatedLobby = await gameApi.show(lobby.id);
      setLobby(updatedLobby);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not refresh lobby.");
    } finally {
      setLoading(false);
    }
  }

  async function handleLeaveLobby() {
    if (!lobby || !user) return;

    setError("");
    setLoading(true);

    try {
      if (lobby.hostId === user.id) {
        await gameApi.close(lobby.id);
      } else {
        await gameApi.leave(lobby.id);
      }

      setLobby(null);
      setScreen("home");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not leave lobby.");
    } finally {
      setLoading(false);
    }
  }

  async function handleReady() {
	  if (!lobby) return;
	
	  setError("");
	  setLoading(true);
	
	  try {
	    await gameApi.ready(lobby.id);
	    const updatedLobby = await gameApi.show(lobby.id);
	    setLobby(updatedLobby);
	  } catch (err) {
	    setError(err instanceof Error ? err.message : "Could not update ready status.");
	  } finally {
	    setLoading(false);
	  }
	}
	
	async function handlePickToken(token: string) {
    if (!lobby) return;

    setError("");
    setLoading(true);

    try {
      await gameApi.chooseToken(lobby.id, token);
      setLobby(await gameApi.show(lobby.id));
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not choose character.");
    } finally {
      setLoading(false);
    }
  }

  async function handleStartGame() {
	  if (!lobby) return;
	
	  setError("");
	  setLoading(true);
	
	  try {
	    await gameApi.start(lobby.id);
	
	    const result = await gameApi.state(lobby.id);
	
	    setGameState(result.state);
	    setScreen("board");
	  } catch (err) {
	    setError(err instanceof Error ? err.message : "Could not start game.");
	  } finally {
	    setLoading(false);
	  }
	}
	
	async function handleGameAction(action: string, params: { position?: number; amount?: number } = {}) {
	  if (!lobby) return;
	
	  setError("");
	  setLoading(true);
	
	  try {
	    const result = await gameApi.play(lobby.id, action, params);
	
	    if (!result.success) {
	      throw new Error(result.error || "Game action failed.");
	    }
	
	    if (result.state) {
	      setGameState(result.state);
	    } else {
	      const updatedState = await gameApi.state(lobby.id);
	      setGameState(updatedState.state);
	    }
	  } catch (err) {
	    setError(err instanceof Error ? err.message : "Game action failed.");
	    playSound("error");
	  } finally {
	    setLoading(false);
	  }
	}

  if (checkingSession) {
    return (
      <main className="home">
        <p className="subtitle">Restoring your session...</p>
      </main>
    );
  }

  if (user) {
    const isHost = lobby?.hostId === user.id;

    return (
      <TokenContext.Provider value={assignTokens(lobby?.players ?? [])}>
      <main className="home">
        <nav className="navbar">
          <div className="logo">TRANS<span>OPOLY</span></div>
          <button className="secondary-button" onClick={handleLogout}>
            Logout
          </button>
        </nav>

        {screen === "home" && (
          <section className="hero">
            <p className="eyebrow">WELCOME TO TRANSOPOLY</p>
            <h1>HELLO, <span>{user.username.toUpperCase()}</span></h1>
            <p className="subtitle">You're logged in. Ready to play?</p>

            <div className="home-actions">
              <button
                className="primary-button"
                onClick={handleCreateGame}
                disabled={loading}
              >
                {loading ? "Please wait..." : "Create Game"}
              </button>

              <button
                className="secondary-button"
                onClick={handleOpenJoin}
                disabled={loading}
              >
                Join Game
              </button>
            </div>

            {error && <p className="auth-error">{error}</p>}
          </section>
        )}

        {screen === "join" && (
          <section className="game-browser">
            <p className="eyebrow">MULTIPLAYER</p>
            <h1>JOIN A GAME</h1>
            <p className="subtitle">Choose an available game to join.</p>

            {error && <p className="auth-error">{error}</p>}

            {games.length === 0 ? (
              <p className="subtitle">No available games right now.</p>
            ) : (
              <div className="game-list">
                {games.map((game) => (
                  <div className="game-entry" key={game.id}>
                    <div>
                      <h3>{game.host}’s game</h3>
                      <p>Players: {game.playerCount}/4</p>
                    </div>

                    <button
                      className="primary-button"
                      onClick={() => handleJoinGame(game.id)}
                      disabled={loading || game.full || game.joined}
                    >
                      {game.joined
                        ? "Already Joined"
                        : game.full
                          ? "Full"
                          : loading
                            ? "Joining..."
                            : "Join"}
                    </button>
                  </div>
                ))}
              </div>
            )}

            <button
              className="secondary-button back-button"
              onClick={() => {
                setScreen("home");
                setError("");
              }}
            >
              Back
            </button>
          </section>
        )}
		{screen === "lobby" && lobby && (
		  <section className="lobby-container">
		    <p className="eyebrow">MULTIPLAYER LOBBY</p>
		    <h1>GAME #{lobby.id}</h1>
		
		    <div className="lobby-status">
		      <span className="status-dot" />
		      WAITING FOR PLAYERS
		    </div>
		
		    <p className="subtitle">
		      {isHost
		        ? "You created this lobby. You're the host."
		        : "You successfully joined this lobby."}
		    </p>
		
		    <div className="lobby-info">
		      <div>
		        <span>YOUR ROLE</span>
		        <strong>{isHost ? "HOST" : "PLAYER"}</strong>
		      </div>
		      <div>
		        <span>PLAYERS</span>
		        <strong>{lobby.players.length}/4</strong>
		      </div>
		    </div>
		
		    <h3 className="lobby-section-title">Players in this lobby</h3>
		
		    <div className="lobby-player-list">
		      {lobby.players.map((player) => (
		        <div className="lobby-player" key={player.playerId}>
		          <span>
		            {player.username}
		            {player.userId === user.id && " (You)"}
		          </span>
		          <span>
		            {player.userId === lobby.hostId ? "HOST" : ""}
		            {player.ready ? " · READY" : " · NOT READY"}
		          </span>
		        </div>
		      ))}
		    </div>
		
		    {error && <p className="auth-error">{error}</p>}
		
		    <TokenPicker
		      myPlayerId={lobby.players.find((p) => p.userId === user.id)?.playerId}
		      chosenByOthers={lobby.players.filter((p) => p.userId !== user.id).map((p) => p.token)}
		      disabled={loading}
		      onPick={handlePickToken}
		    />

		    <div className="lobby-actions">
		      <button
		        className="primary-button"
		        onClick={handleReady}
		        disabled={loading}
		      >
		        {lobby.players.find((p) => p.userId === user.id)?.ready
		          ? "Unready"
		          : "Ready"}
		      </button>
		
		      {isHost && (
		        <button
		          className="primary-button"
		          onClick={handleStartGame}
		          disabled={loading || !lobby.canStart}
		        >
		          {loading ? "Starting..." : "Start Game"}
		        </button>
		      )}
		
		      <button
		        className="secondary-button"
		        onClick={refreshLobby}
		        disabled={loading}
		      >
		        Refresh Lobby
		      </button>
		
		      <button
		        className="danger-button"
		        onClick={handleLeaveLobby}
		        disabled={loading}
		      >
		        {isHost ? "Close Lobby" : "Leave Lobby"}
		      </button>
		    </div>
		  </section>
		)}
		{screen === "board" && lobby && gameState && (
		  <section className="game-container">
		    <div className="game-header">
		      <div>
		        <p className="eyebrow">TRANSOPOLY MULTIPLAYER</p>
		        <h1>GAME #{lobby.id}</h1>
		      </div>
		
		      <button className="secondary-button" onClick={() => setMuted(toggleMuted())}>
		        {muted ? "Sound off" : "Sound on"}
		      </button>

		      <div className="turn-indicator">
		        {gameState.gameOver
		          ? `PLAYER ${gameState.winnerId} WINS!`
		          : `PLAYER ${gameState.currentTurn}'S TURN`}
		      </div>
		    </div>
		
		    <div className="game-layout">
		      <div className="game-board-wrapper">
		        <Board
		          players={gameState.players}
		          boardState={gameState.board}
		        />
		      </div>
		
		      <aside className="game-sidebar">
		        <h2>PLAYERS</h2>
		
		        {gameState.players.map((player) => (
		          <div className="game-player-card" key={player.id}>
		            <div className="game-player-heading">
		              <PlayerToken playerId={player.id} name={player.name} />
		
		              <strong>{player.name}</strong>
		            </div>
		
		            <p>${player.money}</p>
		            <p>Position: {player.position}</p>
		
		            {player.id === gameState.currentTurn && (
		              <span className="host-label">CURRENT TURN</span>
		            )}
		
		            {player.bankrupt && (
		              <span className="auth-error">BANKRUPT</span>
		            )}
		          </div>
		        ))}

				<GameControls state={gameState} loading={loading} onAction={handleGameAction} />
		        {error && <p className="auth-error">{error}</p>}
		      </aside>
		    </div>
		  </section>
		)}

        <footer>TRANSOPOLY © 2026</footer>
      </main>
      </TokenContext.Provider>
    );
  }

  return (
    <main className="home">
      <nav className="navbar">
        <div className="logo">TRANS<span>OPOLY</span></div>
      </nav>

      <section className="auth-container">
        <p className="eyebrow">THE WORLD IS YOURS</p>
        <h1>{mode === "login" ? "WELCOME BACK" : "CREATE ACCOUNT"}</h1>

        <div className="auth-tabs">
          <button
            className={mode === "login" ? "active" : ""}
            onClick={() => {
              setMode("login");
              setError("");
            }}
          >
            Login
          </button>

          <button
            className={mode === "register" ? "active" : ""}
            onClick={() => {
              setMode("register");
              setError("");
            }}
          >
            Register
          </button>
        </div>

        <form onSubmit={handleSubmit}>
          {mode === "register" && (
            <label>
              Username
              <input
                value={username}
                onChange={(e) => setUsername(e.target.value)}
                required
                minLength={3}
                maxLength={16}
              />
            </label>
          )}

          <label>
            Email
            <input
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
            />
          </label>

          <label>
            Password
            <input
              type="password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
            />
          </label>

          {mode === "register" && (
            <label>
              Confirm Password
              <input
                type="password"
                value={confirmation}
                onChange={(e) => setConfirmation(e.target.value)}
                required
              />
            </label>
          )}

          {error && <p className="auth-error">{error}</p>}

          <button className="primary-button auth-submit" disabled={loading}>
            {loading
              ? "Please wait..."
              : mode === "login"
                ? "Login"
                : "Create Account"}
          </button>
        </form>
      </section>

      <footer>TRANSOPOLY</footer>
    </main>
  );
}