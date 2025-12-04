// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { FHE, euint32, ebool } from "@fhevm/solidity/lib/FHE.sol";
import { SepoliaConfig } from "@fhevm/solidity/config/ZamaConfig.sol";

contract CounterfeitDetectionFHE is SepoliaConfig {
    struct EncryptedProduct {
        uint256 id;
        euint32 encryptedRFID;     // Encrypted product RFID/NFC
        euint32 encryptedLogistics; // Encrypted logistics path
        uint256 timestamp;
    }

    struct DecryptedProduct {
        string rfid;
        string logistics;
        bool isRevealed;
        bool isCounterfeit;
    }

    uint256 public productCount;
    mapping(uint256 => EncryptedProduct) public encryptedProducts;
    mapping(uint256 => DecryptedProduct) public decryptedProducts;

    mapping(string => euint32) private counterfeitCounters;
    string[] private monitoredCategories;

    mapping(uint256 => uint256) private requestToProductId;

    event ProductRegistered(uint256 indexed id, uint256 timestamp);
    event DecryptionRequested(uint256 indexed id);
    event ProductDecrypted(uint256 indexed id);
    event CounterfeitDetected(uint256 indexed id);

    modifier onlyRegistrar(uint256 productId) {
        _; // placeholder for access control
    }

    /// @notice Register a new encrypted product
    function registerEncryptedProduct(
        euint32 encryptedRFID,
        euint32 encryptedLogistics
    ) public {
        productCount += 1;
        uint256 newId = productCount;

        encryptedProducts[newId] = EncryptedProduct({
            id: newId,
            encryptedRFID: encryptedRFID,
            encryptedLogistics: encryptedLogistics,
            timestamp: block.timestamp
        });

        decryptedProducts[newId] = DecryptedProduct({
            rfid: "",
            logistics: "",
            isRevealed: false,
            isCounterfeit: false
        });

        emit ProductRegistered(newId, block.timestamp);
    }

    /// @notice Request decryption for a specific product
    function requestProductDecryption(uint256 productId) public onlyRegistrar(productId) {
        EncryptedProduct storage product = encryptedProducts[productId];
        require(!decryptedProducts[productId].isRevealed, "Already decrypted");

        bytes32 ;
        ciphertexts[0] = FHE.toBytes32(product.encryptedRFID);
        ciphertexts[1] = FHE.toBytes32(product.encryptedLogistics);

        uint256 reqId = FHE.requestDecryption(ciphertexts, this.decryptProduct.selector);
        requestToProductId[reqId] = productId;

        emit DecryptionRequested(productId);
    }

    /// @notice Callback function after decryption
    function decryptProduct(
        uint256 requestId,
        bytes memory cleartexts,
        bytes memory proof
    ) public {
        uint256 productId = requestToProductId[requestId];
        require(productId != 0, "Invalid request");

        EncryptedProduct storage eProduct = encryptedProducts[productId];
        DecryptedProduct storage dProduct = decryptedProducts[productId];
        require(!dProduct.isRevealed, "Already decrypted");

        FHE.checkSignatures(requestId, cleartexts, proof);

        string[] memory results = abi.decode(cleartexts, (string[]));

        dProduct.rfid = results[0];
        dProduct.logistics = results[1];
        dProduct.isRevealed = true;

        // Check against authorized paths
        bool counterfeit = !FHE.verifyPath(results[1]);
        dProduct.isCounterfeit = counterfeit;

        if (counterfeit) {
            if (FHE.isInitialized(counterfeitCounters["general"]) == false) {
                counterfeitCounters["general"] = FHE.asEuint32(0);
            }
            counterfeitCounters["general"] = FHE.add(counterfeitCounters["general"], FHE.asEuint32(1));
            emit CounterfeitDetected(productId);
        }

        emit ProductDecrypted(productId);
    }

    /// @notice Get decrypted product information
    function getDecryptedProduct(uint256 productId) public view returns (
        string memory rfid,
        string memory logistics,
        bool isRevealed,
        bool isCounterfeit
    ) {
        DecryptedProduct storage product = decryptedProducts[productId];
        return (product.rfid, product.logistics, product.isRevealed, product.isCounterfeit);
    }

    /// @notice Get total counterfeit count
    function getCounterfeitCount() public view returns (euint32) {
        return counterfeitCounters["general"];
    }

    /// @notice Request decryption for counterfeit count
    function requestCounterfeitCountDecryption() public {
        euint32 count = counterfeitCounters["general"];
        require(FHE.isInitialized(count), "Counterfeit counter not initialized");

        bytes32 ;
        ciphertexts[0] = FHE.toBytes32(count);

        uint256 reqId = FHE.requestDecryption(ciphertexts, this.decryptCounterfeitCount.selector);
        requestToProductId[reqId] = 0; // general counter
    }

    /// @notice Callback for counterfeit count decryption
    function decryptCounterfeitCount(
        uint256 requestId,
        bytes memory cleartexts,
        bytes memory proof
    ) public {
        FHE.checkSignatures(requestId, cleartexts, proof);
        uint32 count = abi.decode(cleartexts, (uint32));
        // Handle decrypted count as needed
    }
}
