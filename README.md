# 🎰 Retro Lottery 98

**Verifiable Windows 98-style CAKE lottery on BNB Smart Chain powered by Chainlink VRF v2.5, with a 0% platform fee PancakeSwap V3 swap and free zero-gas retro crypto arcade games.**

🌐 **Live App:** [https://retrolottery98.com](https://retrolottery98.com)  
🔎 **Verified V3 Smart Contract:** [`0x87C95bAe52F8CEcBad452BC4b748BeacD971744a`](https://bscscan.com/address/0x87C95bAe52F8CEcBad452BC4b748BeacD971744a#code)  
🪙 **Ticket Token (CAKE):** [`0x0E09FaBB73Bd3Ade0a17ECC321fD13a19e81cE82`](https://bscscan.com/token/0x0E09FaBB73Bd3Ade0a17ECC321fD13a19e81cE82)  
✉️ **Support:** [retrolottery98@proton.me](mailto:retrolottery98@proton.me)

---

## ✨ What's Included

1. **`Retro_Lottery_98.exe`** — On-chain CAKE lottery on BNB Smart Chain Mainnet (V3 Pull-Based architecture + Chainlink VRF v2.5).
2. **`Retro_Swap_98.exe`** — Built-in decentralized token swap with **0% platform fee**, routed directly through PancakeSwap V3 Smart Router.
3. **Free Zero-Gas Retro Arcade** — **`Crypto_Sweeper_98.exe`** (Beginner 9×9, Intermediate 16×16, Expert 30×16) and **`Crypto_Solitaire_98.exe`** (Klondike) with a Top 10 Leaderboard (no wallet signature or gas required).

---

## 📜 Lottery Rules & V3 Mechanics

### 1. Ticket Purchase & Cap
* **Price:** `1 CAKE` per ticket.
* **Round Cap:** Maximum **150 tickets** per round.
* **Batch Purchases & Exact Approvals:** Users can buy multiple tickets in a single transaction (`compraBiglietti(uint256)`). The frontend requests an **exact ERC-20 allowance** matching the chosen ticket quantity (no unlimited token approvals).

### 2. Standby Timer (Starts on 1st Ticket) & Permissionless Draw
* **Standby Until First Ticket:** Every new round starts in standby (`READY (24H)`, `scadenzaLotteria == 0`). The immutable **24-hour countdown** begins only when the first ticket of the round is purchased.
* **Instant Draw at 150 Tickets:** If 150 tickets are sold before the 24-hour timer expires, the Chainlink VRF v2.5 draw triggers automatically inside the purchase transaction.
* **Permissionless 24h Draw (≥ 5 Tickets):** Once the 24-hour timer reaches `00:00:00` with at least 5 tickets sold, the **"Draw Winners (24h)"** button unlocks for everyone. Any user can invoke `estraiVincitoriManuale()` to start the Chainlink VRF v2.5 draw — the protocol never relies on a central operator.
* **Auto-Refund Protection (1–4 Tickets):** If only 1 to 4 tickets are sold when the 24-hour timer expires, **"🔄 Claim Refund"** unlocks for everyone. Calling `estraiVincitoriManuale()` returns **100% of CAKE** to the buyers with **0% fee** and immediately resets the next round to standby.

### 3. Certified Randomness & Prize Distribution (Up to 28 Winners)
Winners are derived deterministically from the verified **Chainlink VRF v2.5** random seed using a Fisher-Yates shuffle without replacement (each ticket can win at most once per round).

A **5% maintenance fee** is accrued separately for protocol upkeep and VRF gas funding. The remaining **95% Net Pool** is split across up to **28 winners** on a full 150-ticket round:

| Tier | Allocation | Full 150-Ticket Payout |
| :--- | :--- | :--- |
| 🥇 **1st Place** | 50% of Podium Pool | **58.75 CAKE** |
| 🥈 **2nd Place** | 30% of Podium Pool | **35.25 CAKE** |
| 🥉 **3rd Place** | 20% of Podium Pool | **23.50 CAKE** |
| 🎟️ **4th – 28th Place (25 winners)** | Guaranteed ticket cost recovery | **1.00 CAKE** each |

*When fewer than 150 tickets are sold (5 to 149 tickets), the number of 1 CAKE consolation prizes scales proportionally (`(n * 25) / 150`) and is automatically capped so the 3rd-place prize always remains strictly greater than 1 CAKE.*

### 4. Pull-Based Prize Claims (V3 Upgrade — No Expiration)
To maximize security and keep Chainlink VRF callback gas ultra-low and immune to failed transfers:
* **`fulfillRandomWords`** stores only the verified random seed, records the round as completed, and opens the next round immediately.
* **Claim Anytime:** Winners withdraw their CAKE directly from the contract via **`riscattaPremio(uint256 _round)`** or claim multiple winning rounds in a single transaction via **`riscattaPremiMultipli(uint256[] calldata _rounds)`** using the **"🏆 Claim Prize"** button in the UI.
* **No Expiration:** Unclaimed prizes remain locked in the smart contract indefinitely until withdrawn by the winning wallet.

---

## 🛡️ Security & Transparency

* **Non-Custodial Prize Pool:** Ticket funds remain inside the verified smart contract. The admin has **no function** to withdraw the prize pool or user funds — only the accrued 5% maintenance fee (`ritiraFeeManager()`).
* **Emergency Anti-Lock Refund:** If a VRF request ever stalled due to external network issues, `sbloccaERimborsaEmergenza()` allows the admin only to trigger a **100% refund back to ticket buyers** (never to the admin wallet).
* **Reentrancy Protection:** All state-changing functions (`compraBiglietti`, `estraiVincitoriManuale`, `riscattaPremio`, `riscattaPremiMultipli`, `ritiraFeeManager`, `sbloccaERimborsaEmergenza`) are protected by a `nonReentrant` guard and Checks-Effects-Interactions ordering.
* **Immutable Core Parameters:** Ticket price (`1 CAKE`), max tickets (`150`), round duration (`24 hours`), CAKE token address, and Chainlink VRF Coordinator address are hardcoded as `constant` / `immutable`.

---

## ⚙️ Technical Stack & On-Chain Parameters

| Component | Value |
| :--- | :--- |
| **Network** | BNB Smart Chain Mainnet (`Chain ID: 56`) |
| **Smart Contract (`LotteriaCakeV3`)** | `0x87C95bAe52F8CEcBad452BC4b748BeacD971744a` |
| **Compiler** | Solidity `0.8.19`, EVM `paris`, MIT License |
| **Chainlink VRF v2.5 Coordinator** | `0xd691f04bc0C9a24Edb78af9E005Cf85768F694C9` |
| **VRF Key Hash (200 gwei lane)** | `0x130dba50ad435d4ecc214aad0d5820474137bd68e7e77724144f27c3c377d3d4` |
| **VRF Callback Gas Limit** | `150,000` gas (Pull architecture, native BNB billing) |
| **Frontend** | Static HTML/CSS/JS (`98.css` + `ethers.js v5`) hosted on Cloudflare Workers |
| **Arcade Leaderboard** | Off-chain Top 10 storage via Cloudflare KV (completely separated from lottery smart contract) |

---

## 🔍 Key Smart Contract Functions

* **Read (`view`)**
  * `getTotaleGiocatori()` — Active tickets in the current round (`0..150`).
  * `getMontepremiStimato()` — Current gross prize pool in CAKE (wei).
  * `getPremioRiscattabile(uint256 _round, address _giocatore)` — Returns claimable CAKE amount and claim status for a wallet in a given round.
  * `getStoricoRound(uint256 _round)` / `getStoricoUltimoRound()` — On-chain winners, payouts, and refund flags for any completed round.
* **Write**
  * `compraBiglietti(uint256 _quantita)` — Buys `_quantita` tickets (`1..150`) after CAKE approval.
  * `estraiVincitoriManuale()` — Permissionless trigger after 24h expiry (starts VRF draw if ≥ 5 tickets, or full refund if 1–4 tickets).
  * `riscattaPremio(uint256 _round)` / `riscattaPremiMultipli(uint256[] _rounds)` — Pull-based prize withdrawal for winners.

---

## ⚠️ Disclaimer

This is an open-source, experimental Web3 project on BNB Smart Chain. Interact responsibly and verify the smart contract directly on BscScan before participating.
