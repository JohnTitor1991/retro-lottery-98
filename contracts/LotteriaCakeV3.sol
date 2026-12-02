// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IERC20 {
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

library VRFV2PlusClient {
    bytes4 public constant EXTRA_ARGS_V1_TAG = bytes4(keccak256("VRF ExtraArgsV1"));

    struct ExtraArgsV1 {
        bool nativePayment;
    }

    struct RandomWordsRequest {
        bytes32 keyHash;
        uint256 subId;
        uint16 requestConfirmations;
        uint32 callbackGasLimit;
        uint32 numWords;
        bytes extraArgs;
    }

    function _argsToBytes(ExtraArgsV1 memory extraArgs) internal pure returns (bytes memory bts) {
        return abi.encodeWithSelector(EXTRA_ARGS_V1_TAG, extraArgs);
    }
}

interface IVRFCoordinatorV2Plus {
    function requestRandomWords(VRFV2PlusClient.RandomWordsRequest calldata req) external returns (uint256 requestId);
}

abstract contract VRFConsumerBaseV2Plus {
    error OnlyCoordinatorCanFulfill(address have, address want);

    IVRFCoordinatorV2Plus public immutable s_vrfCoordinator;

    constructor(address _vrfCoordinator) {
        require(_vrfCoordinator != address(0), "Coordinator non valido");
        s_vrfCoordinator = IVRFCoordinatorV2Plus(_vrfCoordinator);
    }

    function fulfillRandomWords(uint256 requestId, uint256[] calldata randomWords) internal virtual;

    function rawFulfillRandomWords(uint256 requestId, uint256[] calldata randomWords) external {
        if (msg.sender != address(s_vrfCoordinator)) {
            revert OnlyCoordinatorCanFulfill(msg.sender, address(s_vrfCoordinator));
        }
        fulfillRandomWords(requestId, randomWords);
    }
}

contract LotteriaCakeV3 is VRFConsumerBaseV2Plus {

    IERC20 public immutable cakeToken;
    address public manager;

    uint256 public constant costoBiglietto = 1 * 10**18;
    uint256 public constant MAX_BIGLIETTI = 150;
    uint256 public constant durataRound = 24 hours;

    // Variabili impacchettate in un unico slot di storage per ridurre il gas della callback VRF
    // scadenzaLotteria == 0 finche non viene venduto il primo biglietto del round
    uint64 public numeroRound = 1;
    uint64 public scadenzaLotteria = 0;
    uint32 public numBigliettiAttuali = 0;
    bool public estrazioneInCorso = false;

    uint256 public ultimoRoundCompletato = 0;
    uint256 public feeManagerAccumulate = 0;
    uint256 public richiestaVrfAttiva = 0;

    struct InfoRound {
        uint256 seed;
        uint32 numBiglietti;
        bool completato;
        bool rimborsato;
    }

    mapping(uint256 => InfoRound) public rounds;
    mapping(uint256 => mapping(uint256 => address)) public bigliettiRound;
    mapping(uint256 => mapping(address => bool)) public premioRiscattato;

    // Parametri Chainlink VRF v2.5 Subscription (modificabili da Admin)
    uint256 public s_subscriptionId;
    bytes32 public keyHash;
    uint32 public callbackGasLimit = 150000;
    uint16 public requestConfirmations = 3;
    uint32 public constant numWords = 1;
    bool public pagaInBnb = true;

    bool private _locked;

    event BigliettiAcquistati(uint256 indexed round, address indexed giocatore, uint256 quantita, uint256 totaleRound);
    event EstrazioneRichiesta(uint256 indexed round, uint256 indexed requestId, uint256 numBiglietti);
    event EstrazioneCompletata(uint256 indexed round, uint256 montepremiTotale, uint256 numBiglietti);
    event RoundRimborsato(uint256 indexed round, uint256 bigliettiRimborsati);
    event PremioRiscattato(uint256 indexed round, address indexed vincitore, uint256 importo);
    event FeeRitirate(address indexed manager, uint256 importo);

    modifier onlyManager() {
        require(msg.sender == manager, "Solo admin");
        _;
    }

    modifier nonReentrant() {
        require(!_locked, "Rientranza bloccata");
        _locked = true;
        _;
        _locked = false;
    }

    // VRF Coordinator ufficiale Chainlink v2.5 su BNB Chain Mainnet:
    // 0xd691f04bc0C9a24Edb78af9E005Cf85768F694C9
    constructor(
        address _indirizzoCake,
        uint256 _subscriptionId,
        bytes32 _keyHash
    )
        VRFConsumerBaseV2Plus(0xd691f04bc0C9a24Edb78af9E005Cf85768F694C9)
    {
        require(_indirizzoCake != address(0), "Indirizzo CAKE non valido");
        require(_subscriptionId > 0, "Subscription ID non valido");
        require(_keyHash != bytes32(0), "KeyHash non valido");

        cakeToken = IERC20(_indirizzoCake);
        manager = msg.sender;
        s_subscriptionId = _subscriptionId;
        keyHash = _keyHash;
        scadenzaLotteria = 0;
        estrazioneInCorso = false;
    }

    // ========================
    // ACQUISTO E CHIUSURA ROUND
    // ========================

    function compraBiglietti(uint256 _quantita) public nonReentrant {
        require(!estrazioneInCorso, "Estrazione in corso");
        require(_quantita > 0, "Quantita non valida");
        require(
            scadenzaLotteria == 0 || block.timestamp < uint256(scadenzaLotteria),
            "Round scaduto: avvia estrazione o rimborso"
        );
        require(uint256(numBigliettiAttuali) + _quantita <= MAX_BIGLIETTI, "Superato limite di 150 biglietti");

        uint256 costoTotale = costoBiglietto * _quantita;
        require(cakeToken.transferFrom(msg.sender, address(this), costoTotale), "Trasferimento fallito. Hai approvato?");

        uint256 roundCorr = uint256(numeroRound);
        uint256 indice = uint256(numBigliettiAttuali);

        // Il timer di 24 ore parte esclusivamente al primo biglietto del round
        if (indice == 0) {
            scadenzaLotteria = uint64(block.timestamp + durataRound);
        }

        for (uint256 i = 0; i < _quantita; i++) {
            bigliettiRound[roundCorr][indice + i] = msg.sender;
        }

        uint256 nuovoTotale = indice + _quantita;
        numBigliettiAttuali = uint32(nuovoTotale);

        emit BigliettiAcquistati(roundCorr, msg.sender, _quantita, nuovoTotale);

        if (nuovoTotale == MAX_BIGLIETTI) {
            _avviaEstrazioneVRF();
        }
    }

    function compraBiglietto() external {
        compraBiglietti(1);
    }

    function estraiVincitoriManuale() external nonReentrant {
        require(!estrazioneInCorso, "Estrazione gia in corso");
        require(numBigliettiAttuali > 0, "Nessun biglietto venduto");
        require(scadenzaLotteria > 0 && block.timestamp >= uint256(scadenzaLotteria), "24h non ancora scadute");

        if (numBigliettiAttuali <= 4) {
            _eseguiRimborso();
            return;
        }

        _avviaEstrazioneVRF();
    }

    function _eseguiRimborso() internal {
        uint256 n = uint256(numBigliettiAttuali);
        uint256 roundCorr = uint256(numeroRound);

        rounds[roundCorr] = InfoRound({
            seed: 0,
            numBiglietti: uint32(n),
            completato: true,
            rimborsato: true
        });

        ultimoRoundCompletato = roundCorr;
        numeroRound = uint64(roundCorr + 1);
        numBigliettiAttuali = 0;
        scadenzaLotteria = 0;
        estrazioneInCorso = false;
        richiestaVrfAttiva = 0;

        for (uint256 i = 0; i < n; i++) {
            require(cakeToken.transfer(bigliettiRound[roundCorr][i], costoBiglietto), "Rimborso fallito");
        }

        emit RoundRimborsato(roundCorr, n);
    }

    function _avviaEstrazioneVRF() internal {
        estrazioneInCorso = true;

        uint256 reqId = s_vrfCoordinator.requestRandomWords(
            VRFV2PlusClient.RandomWordsRequest({
                keyHash: keyHash,
                subId: s_subscriptionId,
                requestConfirmations: requestConfirmations,
                callbackGasLimit: callbackGasLimit,
                numWords: numWords,
                extraArgs: VRFV2PlusClient._argsToBytes(
                    VRFV2PlusClient.ExtraArgsV1({nativePayment: pagaInBnb})
                )
            })
        );

        richiestaVrfAttiva = reqId;
        emit EstrazioneRichiesta(uint256(numeroRound), reqId, uint256(numBigliettiAttuali));
    }

    function fulfillRandomWords(uint256 _requestId, uint256[] calldata randomWords) internal override {
        if (!estrazioneInCorso || _requestId != richiestaVrfAttiva) {
            return;
        }

        uint256 roundCorr = uint256(numeroRound);
        uint256 n = uint256(numBigliettiAttuali);
        uint256 totaleMontepremi = n * costoBiglietto;

        rounds[roundCorr] = InfoRound({
            seed: randomWords[0],
            numBiglietti: uint32(n),
            completato: true,
            rimborsato: false
        });

        ultimoRoundCompletato = roundCorr;
        feeManagerAccumulate += (totaleMontepremi * 5) / 100;

        numeroRound = uint64(roundCorr + 1);
        numBigliettiAttuali = 0;
        scadenzaLotteria = 0;
        estrazioneInCorso = false;
        richiestaVrfAttiva = 0;

        emit EstrazioneCompletata(roundCorr, totaleMontepremi, n);
    }

    // ========================
    // RISCATTO PREMI (PULL)
    // ========================

    function riscattaPremio(uint256 _round) external nonReentrant {
        uint256 importo = _preparaRiscatto(_round, msg.sender);
        require(importo > 0, "Nessun premio da riscattare");
        require(cakeToken.transfer(msg.sender, importo), "Trasferimento premio fallito");
        emit PremioRiscattato(_round, msg.sender, importo);
    }

    function riscattaPremiMultipli(uint256[] calldata _rounds) external nonReentrant {
        require(_rounds.length > 0, "Lista round vuota");
        uint256 totale = 0;

        for (uint256 i = 0; i < _rounds.length; i++) {
            uint256 importo = _preparaRiscatto(_rounds[i], msg.sender);
            if (importo > 0) {
                totale += importo;
                emit PremioRiscattato(_rounds[i], msg.sender, importo);
            }
        }

        require(totale > 0, "Nessun premio da riscattare");
        require(cakeToken.transfer(msg.sender, totale), "Trasferimento premi fallito");
    }

    function _preparaRiscatto(uint256 _round, address _giocatore) internal returns (uint256) {
        InfoRound storage r = rounds[_round];
        require(r.completato && !r.rimborsato, "Round non valido per riscatto");
        require(!premioRiscattato[_round][_giocatore], "Premio gia riscattato");

        (address[] memory vincitori, uint256[] memory premi) = _calcolaVincitoriRound(_round);
        uint256 totale = 0;
        for (uint256 i = 0; i < vincitori.length; i++) {
            if (vincitori[i] == _giocatore) {
                totale += premi[i];
            }
        }

        if (totale > 0) {
            premioRiscattato[_round][_giocatore] = true;
        }
        return totale;
    }

    function _calcolaVincitoriRound(uint256 _round) internal view returns (
        address[] memory vincitori,
        uint256[] memory premi
    ) {
        uint256 n = uint256(rounds[_round].numBiglietti);
        uint256 pool = n * costoBiglietto;
        pool = pool - ((pool * 5) / 100);

        uint256 numConsolazione = (n * 25) / MAX_BIGLIETTI;
        while (numConsolazione > 0 && ((pool - (numConsolazione * costoBiglietto)) * 20) / 100 <= costoBiglietto) {
            numConsolazione--;
        }

        uint256 numVincitori = (n < 3) ? n : (3 + numConsolazione);
        pool = pool - (numConsolazione * costoBiglietto);

        uint256[] memory indici = new uint256[](n);
        for (uint256 i = 0; i < n; i++) {
            indici[i] = i;
        }

        vincitori = new address[](numVincitori);
        premi = new uint256[](numVincitori);

        for (uint256 i = 0; i < numVincitori; i++) {
            uint256 j = i + (uint256(keccak256(abi.encode(rounds[_round].seed, i))) % (n - i));
            uint256 temp = indici[i];
            indici[i] = indici[j];
            indici[j] = temp;

            vincitori[i] = bigliettiRound[_round][indici[i]];
            if (i == 0) premi[i] = pool - ((pool * 30) / 100) - ((pool * 20) / 100);
            else if (i == 1) premi[i] = (pool * 30) / 100;
            else if (i == 2) premi[i] = (pool * 20) / 100;
            else premi[i] = costoBiglietto;
        }
    }

    // ========================
    // FUNZIONI ADMIN
    // ========================

    function ritiraFeeManager() external onlyManager nonReentrant {
        uint256 importo = feeManagerAccumulate;
        require(importo > 0, "Nessuna fee da ritirare");
        feeManagerAccumulate = 0;
        require(cakeToken.transfer(manager, importo), "Trasferimento fee fallito");
        emit FeeRitirate(manager, importo);
    }

    function sbloccaERimborsaEmergenza() external onlyManager nonReentrant {
        if (numBigliettiAttuali == 0) {
            estrazioneInCorso = false;
            richiestaVrfAttiva = 0;
            scadenzaLotteria = 0;
            return;
        }
        _eseguiRimborso();
    }

    function setParametriVRF(
        bytes32 _keyHash,
        uint32 _callbackGasLimit,
        uint16 _requestConfirmations,
        bool _pagaInBnb
    ) external onlyManager {
        require(_keyHash != bytes32(0), "KeyHash non valido");
        require(_callbackGasLimit >= 80000 && _callbackGasLimit <= 2500000, "Gas limit fuori range");
        require(_requestConfirmations >= 3, "Minimo 3 conferme su BSC");
        keyHash = _keyHash;
        callbackGasLimit = _callbackGasLimit;
        requestConfirmations = _requestConfirmations;
        pagaInBnb = _pagaInBnb;
    }

    function setSubscriptionId(uint256 _subscriptionId) external onlyManager {
        require(_subscriptionId > 0, "Subscription ID non valido");
        s_subscriptionId = _subscriptionId;
    }

    // ========================
    // FUNZIONI DI LETTURA (VIEW)
    // ========================

    function getTotaleGiocatori() public view returns (uint256) {
        return uint256(numBigliettiAttuali);
    }

    function getMontepremiStimato() public view returns (uint256) {
        return uint256(numBigliettiAttuali) * costoBiglietto;
    }

    function getPremioRiscattabile(uint256 _round, address _giocatore) external view returns (
        uint256 importo,
        bool giaRiscattato
    ) {
        InfoRound storage r = rounds[_round];
        if (!r.completato || r.rimborsato) {
            return (0, false);
        }

        (address[] memory vincitori, uint256[] memory premi) = _calcolaVincitoriRound(_round);
        uint256 totale = 0;
        for (uint256 i = 0; i < vincitori.length; i++) {
            if (vincitori[i] == _giocatore) {
                totale += premi[i];
            }
        }
        return (totale, premioRiscattato[_round][_giocatore]);
    }

    function getStoricoRound(uint256 _round) public view returns (
        bool completato,
        bool rimborsato,
        address[] memory vincitori,
        uint256[] memory premi
    ) {
        InfoRound storage r = rounds[_round];
        if (!r.completato) {
            return (false, false, new address[](0), new uint256[](0));
        }

        if (r.rimborsato) {
            uint256 n = uint256(r.numBiglietti);
            address[] memory rimborsati = new address[](n);
            uint256[] memory importi = new uint256[](n);
            for (uint256 i = 0; i < n; i++) {
                rimborsati[i] = bigliettiRound[_round][i];
                importi[i] = costoBiglietto;
            }
            return (true, true, rimborsati, importi);
        }

        (vincitori, premi) = _calcolaVincitoriRound(_round);
        return (true, false, vincitori, premi);
    }

    function getStoricoUltimoRound() external view returns (
        uint256 round,
        bool rimborsato,
        address[] memory vincitori,
        uint256[] memory premi
    ) {
        if (ultimoRoundCompletato == 0) {
            return (0, false, new address[](0), new uint256[](0));
        }
        (, bool rimb, address[] memory vinc, uint256[] memory prem) = getStoricoRound(ultimoRoundCompletato);
        return (ultimoRoundCompletato, rimb, vinc, prem);
    }
}