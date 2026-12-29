// temporary code
import Board from "./features/board/components/Board";

export default function App() {
  return (
    <main
      style={{
        minHeight: "100vh",
        display: "flex",
        justifyContent: "center",
        alignItems: "center",
        padding: "20px",
      }}
    >
      <Board />
    </main>
  );
}
