// minisoc_aes_modes_vectors.svh  --  GERADO por scripts/gen_aes_modes_vectors.py. Nao edite a mao.
// Resumos (primeiro bloco, ultimo bloco, XOR e soma de todos os blocos) da saida esperada dos
// casos pseudoaleatorios. Os dados de entrada sao gerados no testbench com SplitMix64
// (semente = id do caso; chave, IV e contador sao as tres primeiras saidas, depois os blocos).

// 21 casos pseudoaleatorios
// caso 1: ECB enc n=1
case_id[0] = 1; case_mode[0] = 3'd0; case_dec[0] = 1'b0; case_n[0] = 1;
case_ovr_valid[0] = 1'b0; case_ovr_ctr[0] = 128'h00000000000000000000000000000000;
case_first[0] = 128'h17f293181c9c105ff4479b865c5346d3; case_last[0] = 128'h17f293181c9c105ff4479b865c5346d3;
case_xor[0] = 128'h17f293181c9c105ff4479b865c5346d3; case_sum[0] = 128'h17f293181c9c105ff4479b865c5346d3;
// caso 2: ECB enc n=2
case_id[1] = 2; case_mode[1] = 3'd0; case_dec[1] = 1'b0; case_n[1] = 2;
case_ovr_valid[1] = 1'b0; case_ovr_ctr[1] = 128'h00000000000000000000000000000000;
case_first[1] = 128'hc851210a58b8a91010316747799ca964; case_last[1] = 128'h318e979320ef56c049868dad26641ac7;
case_xor[1] = 128'hf9dfb6997857ffd059b7eaea5ff8b3a3; case_sum[1] = 128'hf9dfb89d79a7ffd059b7f4f4a000c42b;
// caso 3: ECB enc n=256
case_id[2] = 3; case_mode[2] = 3'd0; case_dec[2] = 1'b0; case_n[2] = 256;
case_ovr_valid[2] = 1'b0; case_ovr_ctr[2] = 128'h00000000000000000000000000000000;
case_first[2] = 128'h33ce4568adae92c7d688c234dab90b00; case_last[2] = 128'h76ccfa6fd39a5dbf1d7695b31f25606d;
case_xor[2] = 128'h4cdb575fbbfb49d107456352f723bfcf; case_sum[2] = 128'h2d5aad841a95a75d6b870190ee244cf5;
// caso 4: ECB dec n=1
case_id[3] = 4; case_mode[3] = 3'd0; case_dec[3] = 1'b1; case_n[3] = 1;
case_ovr_valid[3] = 1'b0; case_ovr_ctr[3] = 128'h00000000000000000000000000000000;
case_first[3] = 128'h8fdff3e2b0c07554c514adc05b09361f; case_last[3] = 128'h8fdff3e2b0c07554c514adc05b09361f;
case_xor[3] = 128'h8fdff3e2b0c07554c514adc05b09361f; case_sum[3] = 128'h8fdff3e2b0c07554c514adc05b09361f;
// caso 5: ECB dec n=2
case_id[4] = 5; case_mode[4] = 3'd0; case_dec[4] = 1'b1; case_n[4] = 2;
case_ovr_valid[4] = 1'b0; case_ovr_ctr[4] = 128'h00000000000000000000000000000000;
case_first[4] = 128'hd62ce6441e017a43571a12090d434ed6; case_last[4] = 128'h12280f8ffd0ca4ce2e489910e8f2538b;
case_xor[4] = 128'hc404e9cbe30dde8d79528b19e5b11d5d; case_sum[4] = 128'he854f5d41b0e1f118562ab19f635a261;
// caso 6: ECB dec n=256
case_id[5] = 6; case_mode[5] = 3'd0; case_dec[5] = 1'b1; case_n[5] = 256;
case_ovr_valid[5] = 1'b0; case_ovr_ctr[5] = 128'h00000000000000000000000000000000;
case_first[5] = 128'he7154e6548cade211be6dc577f0663bf; case_last[5] = 128'h507bfd6a4ceaf23bc447e6d859641bec;
case_xor[5] = 128'hcd1552333a87bce63928764d773cbdc9; case_sum[5] = 128'h73e4058fa9641b62696fb09c3879f60d;
// caso 7: CBC enc n=1
case_id[6] = 7; case_mode[6] = 3'd1; case_dec[6] = 1'b0; case_n[6] = 1;
case_ovr_valid[6] = 1'b0; case_ovr_ctr[6] = 128'h00000000000000000000000000000000;
case_first[6] = 128'he740d4523e99eb1b7cae43bb90d098e7; case_last[6] = 128'he740d4523e99eb1b7cae43bb90d098e7;
case_xor[6] = 128'he740d4523e99eb1b7cae43bb90d098e7; case_sum[6] = 128'he740d4523e99eb1b7cae43bb90d098e7;
// caso 8: CBC enc n=2
case_id[7] = 8; case_mode[7] = 3'd1; case_dec[7] = 1'b0; case_n[7] = 2;
case_ovr_valid[7] = 1'b0; case_ovr_ctr[7] = 128'h00000000000000000000000000000000;
case_first[7] = 128'h7a7278e7d934143327d8f14cac50e17b; case_last[7] = 128'heff13aea43f3c24174436f1dd45a4f52;
case_xor[7] = 128'h9583420d9ac7d672539b9e51780aae29; case_sum[7] = 128'h6a63b3d21d27d6749c1c606a80ab30cd;
// caso 9: CBC enc n=256
case_id[8] = 9; case_mode[8] = 3'd1; case_dec[8] = 1'b0; case_n[8] = 256;
case_ovr_valid[8] = 1'b0; case_ovr_ctr[8] = 128'h00000000000000000000000000000000;
case_first[8] = 128'h8b8ebfe8a35971ed58c0715639147dd7; case_last[8] = 128'h20bbe20b7c7676e9b2480effa60c3d9b;
case_xor[8] = 128'he9e3b630a6e674d362a049074b1fe956; case_sum[8] = 128'hc7a334facbfee5a462072d8434bf03e4;
// caso 10: CBC dec n=1
case_id[9] = 10; case_mode[9] = 3'd1; case_dec[9] = 1'b1; case_n[9] = 1;
case_ovr_valid[9] = 1'b0; case_ovr_ctr[9] = 128'h00000000000000000000000000000000;
case_first[9] = 128'hed8d4e067978ff3fb5add49db631811c; case_last[9] = 128'hed8d4e067978ff3fb5add49db631811c;
case_xor[9] = 128'hed8d4e067978ff3fb5add49db631811c; case_sum[9] = 128'hed8d4e067978ff3fb5add49db631811c;
// caso 11: CBC dec n=2
case_id[10] = 11; case_mode[10] = 3'd1; case_dec[10] = 1'b1; case_n[10] = 2;
case_ovr_valid[10] = 1'b0; case_ovr_ctr[10] = 128'h00000000000000000000000000000000;
case_first[10] = 128'h543abec42fd113bc4e4dda69b9d955b4; case_last[10] = 128'hc7fc3ec66f3e5752e1784bc24083bc93;
case_xor[10] = 128'h93c6800240ef44eeaf3591abf95ae927; case_sum[10] = 128'h1c36fd8a9f0f6b0f2fc6262bfa5d1247;
// caso 12: CBC dec n=256
case_id[11] = 12; case_mode[11] = 3'd1; case_dec[11] = 1'b1; case_n[11] = 256;
case_ovr_valid[11] = 1'b0; case_ovr_ctr[11] = 128'h00000000000000000000000000000000;
case_first[11] = 128'he193bde30caed663fc2bae531e8e3977; case_last[11] = 128'hcbef100b9e073c7deeb8ed79735a2349;
case_xor[11] = 128'h95af2945e142472020922d0971f46d27; case_sum[11] = 128'hd57cfe1e8887ded87b00bc5da4733937;
// caso 13: CTR enc n=1
case_id[12] = 13; case_mode[12] = 3'd5; case_dec[12] = 1'b0; case_n[12] = 1;
case_ovr_valid[12] = 1'b0; case_ovr_ctr[12] = 128'h00000000000000000000000000000000;
case_first[12] = 128'hd4b0a0c4a697465f65b8098fc3e18434; case_last[12] = 128'hd4b0a0c4a697465f65b8098fc3e18434;
case_xor[12] = 128'hd4b0a0c4a697465f65b8098fc3e18434; case_sum[12] = 128'hd4b0a0c4a697465f65b8098fc3e18434;
// caso 14: CTR enc n=2
case_id[13] = 14; case_mode[13] = 3'd5; case_dec[13] = 1'b0; case_n[13] = 2;
case_ovr_valid[13] = 1'b0; case_ovr_ctr[13] = 128'h00000000000000000000000000000000;
case_first[13] = 128'hfebb482daa9f3c2ea6ec38e8dd7f64ff; case_last[13] = 128'h75c8a473ca3046f474b33883edf44da0;
case_xor[13] = 128'h8b73ec5e60af7adad25f006b308b295f; case_sum[13] = 128'h7483eca174cf83231b9f716ccb73b29f;
// caso 15: CTR enc n=256
case_id[14] = 15; case_mode[14] = 3'd5; case_dec[14] = 1'b0; case_n[14] = 256;
case_ovr_valid[14] = 1'b0; case_ovr_ctr[14] = 128'h00000000000000000000000000000000;
case_first[14] = 128'h79bc5e9c6098584e595ad11bcdd34255; case_last[14] = 128'h6dbace9ddd54514f5051c05d9b2678c5;
case_xor[14] = 128'h1287f4bf5721cba59cc26b041ae4a0c3; case_sum[14] = 128'h9e8583db2b0da5dcb8dc911c9641aa29;
// caso 16: CTR dec n=1
case_id[15] = 16; case_mode[15] = 3'd5; case_dec[15] = 1'b1; case_n[15] = 1;
case_ovr_valid[15] = 1'b0; case_ovr_ctr[15] = 128'h00000000000000000000000000000000;
case_first[15] = 128'h65e499200c6399462cad4be56d47f0b1; case_last[15] = 128'h65e499200c6399462cad4be56d47f0b1;
case_xor[15] = 128'h65e499200c6399462cad4be56d47f0b1; case_sum[15] = 128'h65e499200c6399462cad4be56d47f0b1;
// caso 17: CTR dec n=2
case_id[16] = 17; case_mode[16] = 3'd5; case_dec[16] = 1'b1; case_n[16] = 2;
case_ovr_valid[16] = 1'b0; case_ovr_ctr[16] = 128'h00000000000000000000000000000000;
case_first[16] = 128'hc7fc89f4cae49cc2f5cfd3b0f052a712; case_last[16] = 128'h2f1a03ffee1a05192198a6d7b01903fa;
case_xor[16] = 128'he8e68a0b24fe99dbd4577567404ba4e8; case_sum[16] = 128'hf7168df4b8fea1dc17687a88a06bab0c;
// caso 18: CTR dec n=256
case_id[17] = 18; case_mode[17] = 3'd5; case_dec[17] = 1'b1; case_n[17] = 256;
case_ovr_valid[17] = 1'b0; case_ovr_ctr[17] = 128'h00000000000000000000000000000000;
case_first[17] = 128'hbb28a557fe7e28b418fa71102f66bcef; case_last[17] = 128'hcfe2497f929d6d6dad01f7b911a166d6;
case_xor[17] = 128'hed53283062a3b2130b7c7a719644bd46; case_sum[17] = 128'h9e642554601645086d16beebbbd8cc42;
// caso 19: CTR enc carry word3->word2
case_id[18] = 19; case_mode[18] = 3'd5; case_dec[18] = 1'b0; case_n[18] = 3;
case_ovr_valid[18] = 1'b1; case_ovr_ctr[18] = 128'h000000000000000000000000fffffffe;
case_first[18] = 128'hbd3df05e15a0db55678fa597a01bef3e; case_last[18] = 128'h3a82a022eedb7e9602cd0e879238f878;
case_xor[18] = 128'hca7789780bfb79a866d7feb8b72a9b03; case_sum[18] = 128'h45896985f4fd36566df209c7b75e73fb;
// caso 20: CTR enc carry word2->word1
case_id[19] = 20; case_mode[19] = 3'd5; case_dec[19] = 1'b0; case_n[19] = 3;
case_ovr_valid[19] = 1'b1; case_ovr_ctr[19] = 128'h0000000000000000fffffffffffffffe;
case_first[19] = 128'h2893824be874cfe9b0be9f36391f150b; case_last[19] = 128'h25048da82bd8433fbb42361bfcbe6b64;
case_xor[19] = 128'h97affa6cbd9bcc786f26d99efea4576e; case_sum[19] = 128'he7d10583928453d7d0db460570e2a970;
// caso 21: CTR enc wrap 2^128
case_id[20] = 21; case_mode[20] = 3'd5; case_dec[20] = 1'b0; case_n[20] = 3;
case_ovr_valid[20] = 1'b1; case_ovr_ctr[20] = 128'hfffffffffffffffffffffffffffffffe;
case_first[20] = 128'h7f1d7a13b39ba01474cff08d44dd9418; case_last[20] = 128'h2e1bb1d557dc06febdef3a95ccc8d43f;
case_xor[20] = 128'h95744a4c0bb8fc34d255981c2c0bc913; case_sum[20] = 128'h71abad73fb7701f14e347d27b5c4f18b;
