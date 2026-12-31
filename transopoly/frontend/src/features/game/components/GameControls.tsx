import type { EngineState } from "../../../services/gameApi";
import Dice from "./Dice";
import HoldButton from "./HoldButton";

const BANKRUPTCY_ACTION = "declareBankruptcy";

interface GameControlsProps {
  state: EngineState;
  loading: boolean;
  onAction: (action: string, params?: { position?: number; amount?: number }) => void;
}

export default function GameControls({ state, loading, onAction }: GameControlsProps) {
  const { pendingAction, auction, player } = state;
  const myTurn = state.currentTurn === player.id;
  const myBid = pendingAction?.type === "auction" && auction?.activeBidders[0] === player.id;

  if (state.gameOver) return <p>Game over!</p>;

  const button = (label: string, onClick: () => void, style = "primary-button") => (
    <button className={style} onClick={onClick} disabled={loading}>
      {label}
    </button>
  );

  return (
    <div className="game-controls">
      <Dice roll={state.lastRoll} />

      {myTurn && !state.hasRolled && button("Roll dice", () => onAction("roll"))}

      {myTurn && pendingAction?.type === "purchase" && (
        <>
          {button("Buy property", () => onAction("buy", { position: pendingAction.position }))}
          {button("Don’t buy (auction it)", () => onAction("decline"), "secondary-button")}
        </>
      )}

      {myTurn && state.hasRolled && !pendingAction && button("End turn", () => onAction("endTurn"))}

      {myBid && auction && (
        <>
          <p>Current bid: ${auction.currentBid}</p>
          {button(`Bid $${auction.currentBid + 10}`, () => onAction("bid", { amount: auction.currentBid + 10 }))}
          {button("Pass", () => onAction("passAuction"), "secondary-button")}
        </>
      )}

      {!player.bankrupt && (
        <details className="bankruptcy">
          <summary>Give up</summary>
          <HoldButton
            label="Hold 3s to declare bankruptcy"
            disabled={loading}
            onConfirm={() => onAction(BANKRUPTCY_ACTION)}
          />
        </details>
      )}
    </div>
  );
}