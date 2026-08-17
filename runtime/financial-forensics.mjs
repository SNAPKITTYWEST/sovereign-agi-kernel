// Application 4: Financial Forensics — Anti-Structuring Detection
// Assign DSS amounts to transfer channels. Observed total flow uniquely
// determines channel count. Structuring (splitting into many sub-threshold
// transfers) becomes detectable because total reveals the split count.

import { computeGreedySequence, buildCardinalityTable } from './greedy.mjs';

export function runFinancialForensicsDemo() {
  console.log('='.repeat(70));
  console.log('  ANTI-STRUCTURING DETECTION via DSS FORENSICS');
  console.log('  "How many channels used?" from aggregate flow alone');
  console.log('='.repeat(70));
  console.log();

  const NUM_CHANNELS = 10;
  const weights = computeGreedySequence(NUM_CHANNELS);
  const table = buildCardinalityTable(weights);

  // Scale weights to realistic dollar amounts (multiply by $1000 base)
  const BASE = 1000;
  const scaledWeights = weights.map(w => w * BASE);

  const channelNames = [
    'Wire-A', 'Wire-B', 'ACH-1', 'ACH-2', 'Crypto-1',
    'Crypto-2', 'Check', 'Cash', 'P2P-App', 'IntlWire'
  ];

  console.log(`Monitoring ${NUM_CHANNELS} transfer channels`);
  console.log(`Channel weights ($ amounts that identify channel count):`);
  for (let i = 0; i < NUM_CHANNELS; i++) {
    console.log(`  ${channelNames[i].padEnd(12)} = $${scaledWeights[i].toLocaleString()}`);
  }
  console.log();

  // Simulate suspicious activity
  const transactions = [
    {
      name: 'Normal: single large wire',
      channels: [0],
      description: 'Legitimate business payment'
    },
    {
      name: 'Structuring: 3 channels under $10k',
      channels: [2, 3, 7],
      description: 'Split across ACH-1, ACH-2, Cash to avoid CTR'
    },
    {
      name: 'Layering: 5 channel spray',
      channels: [0, 2, 4, 6, 8],
      description: 'Wire + ACH + Crypto + Check + P2P laundering'
    },
    {
      name: 'Smurfing: 7 channel max spread',
      channels: [0, 1, 3, 5, 6, 7, 9],
      description: 'Maximum channel diversity to obscure origin'
    },
    {
      name: 'Normal: 2 channel business',
      channels: [0, 9],
      description: 'Domestic wire + International wire (legitimate trade)'
    },
  ];

  console.log('TRANSACTION ANALYSIS:');
  console.log('-'.repeat(70));

  const STRUCTURING_THRESHOLD = 3; // Flag if > 3 channels used

  for (const tx of transactions) {
    const activeWeights = tx.channels.map(i => weights[i]);
    const rawSum = activeWeights.reduce((a, b) => a + b, 0);
    const detectedChannels = table.get(rawSum) ?? -1;
    const flagged = detectedChannels > STRUCTURING_THRESHOLD;

    const dollarAmount = tx.channels.map(i => scaledWeights[i]).reduce((a,b) => a+b, 0);

    console.log(`\n  ${tx.name}`);
    console.log(`    Description: ${tx.description}`);
    console.log(`    Aggregate flow: $${dollarAmount.toLocaleString()}`);
    console.log(`    DSS channel count: ${detectedChannels}`);
    console.log(`    Status: ${flagged ? 'FLAGGED (possible structuring)' : 'CLEAR'}`);
    if (flagged) {
      console.log(`    SAR trigger: ${detectedChannels} channels > threshold of ${STRUCTURING_THRESHOLD}`);
    }
  }

  console.log('\n' + '-'.repeat(70));
  console.log('\nREGULATORY ADVANTAGE:');
  console.log('  BSA/AML requirement: detect structuring patterns');
  console.log('  Traditional: requires full transaction itemization');
  console.log('  DSS method: aggregate flow total ALONE reveals channel count');
  console.log('  No false negatives: DSS guarantees sum -> count is injective across cardinalities');
  console.log();

  return { weights, transactions, table };
}
