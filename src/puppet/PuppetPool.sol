// SPDX-License-Identifier: MIT
// Damn Vulnerable DeFi v4 (https://damnvulnerabledefi.xyz)
pragma solidity =0.8.25;

import {
    ReentrancyGuard
} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";
import {DamnValuableToken} from "../DamnValuableToken.sol";

interface IDvtEthOracle {
    // 返回：1 个 DVT 值多少 wei ETH，以及这条价格的更新时间
    function priceEthPerDvt()
        external
        view
        returns (uint256 priceWad, uint256 updatedAt);
}

contract PuppetPool is ReentrancyGuard {
    using Address for address payable;

    uint256 public constant DEPOSIT_FACTOR = 2;
    uint256 public constant MAX_ORACLE_AGE = 1 hours;
    error InvalidOraclePrice();

    DamnValuableToken public immutable token;
    IDvtEthOracle public immutable ethOracle;
    // ethOracle = IDvtEthOracle(oracleAddress);

    mapping(address => uint256) public deposits;

    error NotEnoughCollateral();
    error TransferFailed();

    event Borrowed(
        address indexed account,
        address recipient,
        uint256 depositRequired,
        uint256 borrowAmount
    );

    // constructor(address tokenAddress, address uniswapPairAddress) {
    constructor(address tokenAddress, address oracleAddress) {
        token = DamnValuableToken(tokenAddress);
        // uniswapPair = uniswapPairAddress;
        ethOracle = IDvtEthOracle(oracleAddress);
    }

    // Allows borrowing tokens by first depositing two times their value in ETH
    function borrow(
        uint256 amount,
        address recipient
    ) external payable nonReentrant {
        uint256 depositRequired = calculateDepositRequired(amount);

        if (msg.value < depositRequired) {
            revert NotEnoughCollateral();
        }

        if (msg.value > depositRequired) {
            unchecked {
                payable(msg.sender).sendValue(msg.value - depositRequired);
            }
        }

        unchecked {
            deposits[msg.sender] += depositRequired;
        }

        // Fails if the pool doesn't have enough tokens in liquidity
        if (!token.transfer(recipient, amount)) {
            revert TransferFailed();
        }

        emit Borrowed(msg.sender, recipient, depositRequired, amount);
    }

    function calculateDepositRequired(
        uint256 amount
    ) public view returns (uint256) {
        return (amount * _computeOraclePrice() * DEPOSIT_FACTOR) / 10 ** 18;
    }

    function _computeOraclePrice() private view returns (uint256) {
        // calculates the price of the token in wei according to Uniswap pair
        // return uniswapPair.balance * (10 ** 18) / token.balanceOf(uniswapPair);
        // 使用 oracle 来计算价格，而不是使用 uniswap 储备量来计算价格
        // pricedWad是一个平均价格，updatedAt是这个价格的更新时间
        (uint256 priceWad, uint256 updatedAt) = ethOracle.priceEthPerDvt();
        if (priceWad == 0 ||
            updatedAt > block.timestamp ||
            block.timestamp - updatedAt > MAX_ORACLE_AGE
        ) {
            revert InvalidOraclePrice();
        }
        return priceWad;
    }
}
