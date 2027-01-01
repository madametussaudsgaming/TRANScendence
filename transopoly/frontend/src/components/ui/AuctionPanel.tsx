import type { EngineState } from "../../../services/gameApi";
import PlayerToken from "../../board/components/PlayerToken";

const RAISES = [10, 50, 100];

interface AuctionPanelProps {
  state: EngineState;
  loading: boolean;
  onAction: (action: string, params?: { amount?: number }) => void;
}

export default function AuctionPanel({ state, loading, onAction }: AuctionPanelProps) {
  const { auction, players, player, board } = state;
  if (!auction) return null;

  const findPlayer = (id: number | null) => players.find((p) => p.id === id);
  const bidder = findPlayer(auction.activeBidders[0]);
  const leader = findPlayer(auction.highestBidder);
  const myTurn = bidder?.id === player.id;

  return (
    <div className="auction" role="dialog" aria-label="Auction">
      <h2>Auction: {board[auction.position]?.name ?? `Tile ${auction.position}`}</h2>
      <p className="auction-bid">${auction.currentBid}</p>
      <p>{leader ? `Highest bidder: ${leader.name}` : "No bids yet"}</p>

      {bidder && (
        <p className="auction-turn">
          <PlayerToken playerId={bidder.id} name={bidder.name} />
          {myTurn ? "Your turn to bid" : `Waiting for ${bidder.name}`}
        </p>
      )}

      {myTurn && (
        <div className="auction-actions">
          {RAISES.map((raise) => {
            const amount = auction.currentBid + raise;
            return (
              <button
                key={raise}
                className="primary-button"
                disabled={loading || amount > player.money}
                onClick={() => onAction("bid", { amount })}
              >
                Bid ${amount}
              </button>
            );
          })}
          <button className="secondary-button" disabled={loading} onClick={() => onAction("passAuction")}>
            Pass
          </button>
        </div>
      )}
    </div>
  );
}