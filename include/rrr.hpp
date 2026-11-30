#include "bitvector.hpp"
#include "uvector.hpp"

#include <algorithm>
#include <vector>
#include <cmath>

using namespace std;

#define ULL unsigned long long

#ifndef RAMANRAO
#define RAMANRAO

struct rrrtable {
    std::vector<std::vector<TYPE>> lookuptable;
    std::vector<TYPE> pattern_to_class;
    std::vector<ULL> offset_width;

    explicit rrrtable(uint16_t block_size) {
        // lookuptable[c][o] = o-th pattern of block_size bits with popcount c (rrr class/offset decoding).
        pattern_to_class.assign(1ULL << block_size, 0);
        lookuptable.assign(block_size + 1, std::vector<TYPE>());
        for (TYPE p = 0; p < (1ULL << block_size); p++) {
            unsigned c = std::__popcount(p);
            pattern_to_class[p] = lookuptable[c].size();
            lookuptable[c].push_back(p);
        }
        offset_width.assign(block_size + 1, 0);
        for (unsigned k = 0; k <= block_size; k++)
            offset_width[k] = ceil(log2(lookuptable[k].size()));
    }
};

class rrr {
private:
    ULL superblock_size;    // ((log n)**2)
    ULL *partial_rankc;     // absolute cumulative rank at the start of each superblock
    ULL total_superblocks; 
    ULL *superblock_ptr;

    uint16_t blocks_per_superblock;

    UVector block_ranks;    // rank at the start of each chunk, relative to its superblock
    UVector block_class;    // block class aka num of 1's until i'th index

    BitVector offsets;         // exact unique bit pattern (permutation) of a block among all possible combinations in its class
    UVector offsets_size_ptr;  // make it possible to know where the i'th block offset starts given offsets variable width

    const rrrtable *table;

public:
    ULL n;                   // Bitvector->size()
    ULL total_ones;
    ULL total_blocks;       // blocks_per_superblock * total_superblocks  
    uint16_t block_size;    // (1/2 log n)

    static uint16_t chunk_size(BitVector *B) {
        ULL n = B->size();
        unsigned logn = ceil(log2(max<ULL>(n, 2)));
        return max(1u, logn / 2);
    }

    rrr(BitVector *B, const rrrtable *table);

    ULL rank0(ULL i);
    ULL rank1(ULL i);

    void build_select(BitVector *B);
    ULL select0(BitVector *B, ULL i);
    ULL select1(BitVector *B, ULL i);

    uint32_t decode_block(ULL j) const;

    void print();

    ~rrr();
};

#endif
